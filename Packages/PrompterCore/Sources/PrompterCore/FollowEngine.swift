/// How the cursor advances.
public enum FollowMode: String, Sendable, CaseIterable, Codable {
    case voice, timed, manual
}

/// Snapshot the UI renders. Word indices refer to `ScriptDocument.words`.
public struct FollowState: Equatable, Sendable {
    /// Token cursor: index of the next expected spoken token.
    public var cursor: Int
    /// Word to highlight as "current" (nil when finished or the script is empty).
    public var currentWord: Int?
    /// Word indices highlighted as look-ahead (after currentWord).
    public var lookAhead: [Int]
    public var isPaused: Bool
    public var isFinished: Bool
    public var mode: FollowMode
}

/// Drives the cursor from recognized partial transcripts, audio level, time and manual input.
/// Pure value type: the app feeds it events with explicit timestamps (seconds), which makes it testable.
public struct FollowEngine: Sendable {
    public struct Config: Sendable, Equatable {
        public var lookAheadCount = 4
        public var pauseAfter = 1.2
        public var silenceThresholdDBFS = -45.0
        public var wordsPerMinute = 150.0
        /// A transcript can only count as restarted when nothing new was recognized for this long before it: the
        /// recognizer starts over after a pause, while its revisions arrive within a few tenths of a second.
        public var restartGap = 0.8
        public var aligner = Aligner.Config()
        public init() {}
    }

    public let script: ScriptDocument
    public var config: Config
    public private(set) var mode: FollowMode
    public private(set) var cursor = 0
    public private(set) var manualPause = false

    private let aligner: Aligner
    private var epoch = -1
    private var epochTokens: [String] = []
    /// Leading tokens of the current epoch already used as evidence (a high-water mark; rewrites never lower it).
    private var consumed = 0
    private var previousTail: [String] = []
    /// Where speech last moved the cursor. Manual moves do not change it, so a rewrite of words already heard can
    /// never undo a nudge.
    private var heardCursor = 0
    /// First tokens of a transcript whose words were discarded (manual move, mode switch). Those words never moved
    /// the cursor, so they can land past `heardCursor`; a transcript starting the same way is their rewrite.
    private var discardedLead: [String] = []
    /// Leading tokens of the current epoch that were heard before a recording started: they are not even context.
    private var contextFloor = 0
    /// Set when a recording starts: the next task must not take the task before it as context.
    private var contextCut = false
    private var lastTokenTime = -Double.infinity
    private var lastLoudTime = -Double.infinity
    private var lastLevelTime = -Double.infinity
    private var now = 0.0
    private var timedCarry = 0.0
    private var lastTick: Double?

    public init(script: ScriptDocument, mode: FollowMode = .voice, config: Config = Config()) {
        self.script = script
        self.mode = mode
        self.config = config
        self.aligner = Aligner(config: config.aligner)
    }

    // MARK: Events

    /// A (partial or final) transcript for recognition task `epoch`. Each call carries the whole epoch transcript so far.
    /// A result for an older epoch (a finished task reporting late) is ignored.
    public mutating func ingest(transcript: String, epoch: Int, at time: Double) {
        now = max(now, time)
        guard epoch >= self.epoch else { return }
        let tokens = Normalizer.transcriptTokens(transcript)
        if epoch != self.epoch {
            previousTail = contextCut ? [] : Array((previousTail + epochTokens).suffix(config.aligner.hypothesisWindow))
            contextCut = false
            contextFloor = 0
            self.epoch = epoch
            epochTokens = []
            consumed = 0
            discardedLead = []
        }
        guard tokens != epochTokens, !tokens.isEmpty else { return }
        if time - lastTokenTime >= config.restartGap, Self.isRestart(tokens, after: epochTokens) {
            // On-device recognition can start a new transcript after a pause while the same task runs on. Its tokens
            // are new speech, as in a new epoch, so the usual rules apply (next word, re-take after three words), also
            // after Restart Script or a nudge back. No context from before the pause: with it, a re-take's first word
            // could match a copy of that word a few words ahead and jump there.
            previousTail = []
            consumed = 0
            discardedLead = []
            contextFloor = 0
        }
        let grew = tokens.count > epochTokens.count || tokens.last != epochTokens.last
        epochTokens = tokens
        if grew { lastTokenTime = time; lastLoudTime = max(lastLoudTime, time) }
        guard mode == .voice, !manualPause else { return }
        let window = config.aligner.hypothesisWindow
        let fresh = tokens.count - consumed
        if fresh > 0 {
            // Only tokens past the high-water mark are evidence; older ones only give context.
            let hypothesis = Array((previousTail + tokens.dropFirst(min(contextFloor, tokens.count))).suffix(window))
            if let r = aligner.align(script: script.tokens, cursor: cursor, hypothesis: hypothesis, newTokens: fresh) {
                follow(r, tokens: tokens)
            }
        } else {
            // Not past the mark: usually a shrunk or rewritten partial, which adds no evidence. A restarted transcript
            // can still look like one (it began with the same words, e.g. "I ..."). Read it as new speech after the
            // words heard last: if that carries the cursor forward past the furthest point speech has reached, it is
            // new speech, and its tokens become the evidence. Rewrites of heard words land at or before that point.
            // Its own words only: older context could pull a single matching word ahead.
            let hypothesis = Array(tokens.suffix(window))
            if !rewritesDiscardedWords(tokens),
               let r = aligner.align(script: script.tokens, cursor: cursor, hypothesis: hypothesis, newTokens: tokens.count),
               r.cursor > max(cursor, heardCursor) {
                previousTail = []
                follow(r, tokens: tokens)
            }
        }
    }

    /// The recognizer started a new transcript instead of revising the previous one: the new one is much shorter
    /// (a revision drops a word or two at the end), or none of its first three tokens is among the old one's first
    /// three (a revision keeps the beginning, even when it splits or merges a word there).
    static func isRestart(_ new: [String], after old: [String]) -> Bool {
        guard !old.isEmpty, !new.isEmpty else { return false }
        if new.count * 2 <= old.count && old.count - new.count >= 3 { return true }
        let oldStart = old.prefix(3)
        return !new.prefix(3).contains { token in oldStart.contains { TokenSimilarity.isMatch(token, $0) } }
    }

    /// True when `tokens` begins like the transcript discarded last (its first one or two tokens match).
    private func rewritesDiscardedWords(_ tokens: [String]) -> Bool {
        let k = min(discardedLead.count, tokens.count)
        guard k > 0 else { return false }
        return (0..<k).allSatisfy { TokenSimilarity.isMatch(tokens[$0], discardedLead[$0]) }
    }

    private mutating func follow(_ r: Aligner.Result, tokens: [String]) {
        cursor = r.cursor
        consumed = tokens.count - r.unusedTail
        heardCursor = r.cursor
    }

    /// Current input level in dBFS (e.g. RMS of the latest buffer).
    public mutating func audioLevel(dbfs: Double, at time: Double) {
        now = max(now, time)
        lastLevelTime = time
        if dbfs >= config.silenceThresholdDBFS { lastLoudTime = time }
    }

    /// Advances time; drives timed mode.
    public mutating func tick(at time: Double) {
        let previous = lastTick ?? time
        lastTick = time
        now = max(now, time)
        guard mode == .timed, !manualPause, !autoPaused, !isFinished else { return }
        timedCarry += max(0, time - previous) * config.wordsPerMinute / 60
        while timedCarry >= 1, !isFinished {
            timedCarry -= 1
            moveWords(by: 1)
        }
    }

    public mutating func setManualPause(_ paused: Bool) { manualPause = paused }

    /// Words heard so far stop counting as evidence (e.g. a take was played back and the mic heard it).
    public mutating func discardHeardSpeech() { discardHeardTokens() }

    /// Switching modes discards the words already heard, so speech from a non-voice period is never evidence.
    public mutating func setMode(_ newMode: FollowMode) {
        mode = newMode
        timedCarry = 0
        discardHeardTokens()
    }

    /// Moves the cursor by `delta` words that carry spoken tokens (negative = back); punctuation-only words
    /// such as "—" are stepped over and never counted. Clamped to the script. Used by scroll / arrow keys / timed mode.
    /// Words already heard stop counting as evidence, so the move sticks until George says something new.
    public mutating func moveWords(by delta: Int) {
        var w = script.wordIndex(forTokenCursor: cursor)
        var remaining = abs(delta)
        let step = delta < 0 ? -1 : 1
        while remaining > 0 {
            let next = w + step
            if next < 0 { w = 0; break }
            if next >= script.words.count { w = script.words.count; break }
            w = next
            if !script.words[w].spoken.isEmpty { remaining -= 1 }
        }
        cursor = script.tokenCursor(forWord: w)
        discardHeardTokens()
    }

    /// Jumps to the start of the script.
    public mutating func reset() {
        cursor = 0; timedCarry = 0
        discardHeardTokens()
    }

    /// A recording starts: the take is read from the top. Back to the first word, a manual pause is lifted, and
    /// nothing heard before this moment counts any more, neither as evidence nor as context for what comes next.
    public mutating func resetForRecording() {
        cursor = 0
        timedCarry = 0
        heardCursor = 0
        manualPause = false
        discardHeardTokens()
        contextFloor = epochTokens.count
        contextCut = true
    }

    private mutating func discardHeardTokens() {
        consumed = max(consumed, epochTokens.count)
        previousTail = []
        if !epochTokens.isEmpty { discardedLead = Array(epochTokens.prefix(2)) }
    }

    // MARK: Derived state

    public var isFinished: Bool { cursor >= script.tokens.count }

    /// Paused automatically: nothing new recognized and the mic quiet for `pauseAfter` seconds.
    /// Timed mode pauses on a quiet mic only while level readings are arriving; with no mic it just runs.
    public var autoPaused: Bool {
        switch mode {
        case .voice: return now - lastTokenTime >= config.pauseAfter && now - lastLoudTime >= config.pauseAfter
        case .timed: return now - lastLevelTime < Self.levelTimeout && now - lastLoudTime >= config.pauseAfter
        case .manual: return false
        }
    }

    /// Level readings older than this mean no mic is feeding the engine.
    static let levelTimeout = 1.0

    public var state: FollowState {
        let finished = isFinished
        let current: Int? = finished ? nil : script.wordIndex(forTokenCursor: cursor)
        var ahead: [Int] = []
        if let c = current {
            var w = c + 1
            while ahead.count < config.lookAheadCount && w < script.words.count {
                if !script.words[w].spoken.isEmpty { ahead.append(w) }
                w += 1
            }
        }
        return FollowState(cursor: cursor, currentWord: current, lookAhead: ahead,
                           isPaused: manualPause || autoPaused, isFinished: finished, mode: mode)
    }
}
