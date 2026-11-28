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
            previousTail = Array((previousTail + epochTokens).suffix(config.aligner.hypothesisWindow))
            self.epoch = epoch
            epochTokens = []
            consumed = 0
        }
        guard tokens != epochTokens, !tokens.isEmpty else { return }
        let grew = tokens.count > epochTokens.count || tokens.last != epochTokens.last
        epochTokens = tokens
        if grew { lastTokenTime = time; lastLoudTime = max(lastLoudTime, time) }
        guard mode == .voice, !manualPause else { return }
        // Only tokens past the high-water mark are evidence; a shrunk or rewritten partial adds none.
        let fresh = tokens.count - consumed
        guard fresh > 0 else { return }
        let hypothesis = Array((previousTail + tokens).suffix(config.aligner.hypothesisWindow))
        if let r = aligner.align(script: script.tokens, cursor: cursor, hypothesis: hypothesis, newTokens: fresh) {
            cursor = r.cursor
            consumed = tokens.count - r.unusedTail
        }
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

    private mutating func discardHeardTokens() {
        consumed = max(consumed, epochTokens.count)
        previousTail = []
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
