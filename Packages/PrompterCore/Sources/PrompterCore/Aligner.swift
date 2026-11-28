/// Bounded local alignment of recent recognized tokens against the script around the cursor.
public struct Aligner: Sendable {
    public struct Config: Sendable, Equatable {
        public var hypothesisWindow = 6
        public var backWindow = 15
        public var forwardWindow = 40
        public var minScore = 3.0
        /// Minimum score for a single unique long-word match (>= 6 chars, only one in the window).
        public var minSingleScore = 1.8
        public var bigJump = 12
        /// Consecutive newly spoken matches needed before the cursor may move backwards (a re-take).
        public var retakeRun = 3
        public init() {}
    }

    public struct Result: Equatable, Sendable {
        /// New cursor (index of next expected script token).
        public let cursor: Int
        public let score: Double
        public let matches: Int
        /// 0 when the alignment ended on the newest hypothesis token, 1 when it ended on the one before it.
        public let unusedTail: Int
    }

    public let config: Config
    public init(config: Config = Config()) { self.config = config }

    /// Returns the new cursor, or nil if no candidate passes the acceptance rules.
    /// `newTokens` is how many of the trailing hypothesis tokens have not been used as evidence before
    /// (default: all of them). Older tokens only give context: a candidate must end on a new token, and a
    /// backward jump (re-take) needs its run of 3 to be made of new tokens.
    public func align(script: [String], cursor: Int, hypothesis: [String], newTokens: Int? = nil) -> Result? {
        let h = Array(hypothesis.suffix(config.hypothesisWindow))
        guard !h.isEmpty, !script.isEmpty else { return nil }
        let fresh = min(newTokens ?? h.count, h.count)
        guard fresh >= 1 else { return nil }
        let lo = max(0, cursor - config.backWindow)
        let hi = min(script.count, cursor + config.forwardWindow)
        guard lo < hi else { return nil }
        let s = Array(script[lo..<hi])
        let n = h.count, m = s.count
        // score[i][j], matchCount[i][j], curRun[i][j] (consecutive matches ending here), for alignments
        // ending with h[i-1] vs s[j-1]. Local: never below 0.
        var score = [[Double]](repeating: [Double](repeating: 0, count: m + 1), count: n + 1)
        var matchCount = [[Int]](repeating: [Int](repeating: 0, count: m + 1), count: n + 1)
        var curRun = [[Int]](repeating: [Int](repeating: 0, count: m + 1), count: n + 1)
        for i in 1...n {
            for j in 1...m {
                let sim = TokenSimilarity.similarity(h[i - 1], s[j - 1])
                let isMatch = sim >= TokenSimilarity.matchThreshold
                let diag = score[i - 1][j - 1] + (isMatch ? 2 * sim : -1)
                let up = score[i - 1][j] - 1      // extra spoken word
                let left = score[i][j - 1] - 1    // skipped script word
                var best = 0.0, mc = 0, cr = 0
                if diag > best {
                    best = diag
                    mc = matchCount[i - 1][j - 1] + (isMatch ? 1 : 0)
                    cr = isMatch ? curRun[i - 1][j - 1] + 1 : 0
                }
                if up > best { best = up; mc = matchCount[i - 1][j]; cr = 0 }
                if left > best { best = left; mc = matchCount[i][j - 1]; cr = 0 }
                score[i][j] = best; matchCount[i][j] = mc; curRun[i][j] = cr
            }
        }
        // Candidate ends: the alignment ends on a matched pair and consumes the last hypothesis token (row n),
        // or the last-but-one (row n-1) when the newest token is still a partial / misrecognized (penalty 1).
        var bestResult: Result?
        var bestKey: (Double, Int) = (-1, Int.max)
        let rows = n >= 2 && fresh >= 2 ? [n, n - 1] : [n]
        for i in rows {
            let penalty = i == n ? 0.0 : 1.0
            let freshUsed = fresh - (n - i)   // new tokens at or before row i
            for j in 1...m {
                guard curRun[i][j] >= 1 else { continue }
                let sc = score[i][j] - penalty
                let newCursor = lo + j
                let mc = matchCount[i][j]
                let strong = sc >= config.minScore && mc >= 2
                let single = i == n && sc >= config.minSingleScore && isUniqueLongMatch(h[i - 1], at: j - 1, in: s)
                // The newest token is the very word expected next: a one-word step needs no second word, so a lone
                // first word (script start, nothing heard before it) is not held back until the next word arrives.
                let expected = i == n && newCursor == cursor + 1
                guard strong || single || expected else { continue }
                let jump = newCursor - cursor
                if jump > config.bigJump && mc < 3 { continue }
                // Going back (re-take) needs >= 3 consecutive matches ending at the candidate, all newly spoken.
                if newCursor < cursor && min(curRun[i][j], freshUsed) < config.retakeRun { continue }
                // Prefer higher score; tie -> nearest at/after cursor.
                let distance = jump >= 0 ? jump : 1000 - jump
                if sc > bestKey.0 + 1e-9 || (abs(sc - bestKey.0) < 1e-9 && distance < bestKey.1) {
                    bestKey = (sc, distance)
                    bestResult = Result(cursor: newCursor, score: sc, matches: mc, unusedTail: n - i)
                }
            }
        }
        return bestResult
    }

    private func isUniqueLongMatch(_ token: String, at index: Int, in s: [String]) -> Bool {
        guard token.count >= 6, TokenSimilarity.isMatch(token, s[index]) else { return false }
        return s.enumerated().filter { TokenSimilarity.isMatch(token, $0.element) }.count == 1
    }
}
