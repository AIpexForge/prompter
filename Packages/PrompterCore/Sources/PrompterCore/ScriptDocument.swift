import Foundation

/// One displayed word of the script. `spoken` may be empty (e.g. "—"), in which case it is skipped for matching.
public struct ScriptWord: Equatable, Sendable {
    public let display: String
    public let spoken: [String]
    public let lineIndex: Int
}

/// A parsed script: display words plus a flat array of spoken tokens mapped back to words.
public struct ScriptDocument: Equatable, Sendable {
    public let words: [ScriptWord]
    /// Flat spoken tokens used by the aligner.
    public let tokens: [String]
    /// tokenWord[i] = index into `words` of spoken token i.
    public let tokenWord: [Int]

    public init(text: String) {
        var words: [ScriptWord] = []
        var tokens: [String] = []
        var tokenWord: [Int] = []
        let cleaned = ScriptDocument.stripMarkdown(text)
        for (lineIndex, line) in cleaned.components(separatedBy: .newlines).enumerated() {
            for raw in line.split(whereSeparator: { $0 == " " || $0 == "\t" }) {
                let display = String(raw)
                // A hashtag ("#shorts") is for the video description, not read out: shown, never matched.
                let spoken = ScriptDocument.isHashtag(display) ? [] : Normalizer.tokens(for: display)
                words.append(ScriptWord(display: display, spoken: spoken, lineIndex: lineIndex))
                for t in spoken { tokens.append(t); tokenWord.append(words.count - 1) }
            }
        }
        self.words = words
        self.tokens = tokens
        self.tokenWord = tokenWord
    }

    /// "#" followed by a letter. "#1" is not a hashtag (it reads as "one").
    static func isHashtag(_ word: String) -> Bool {
        guard word.hasPrefix("#"), let second = word.dropFirst().first else { return false }
        return second.isLetter
    }

    /// Removes common Markdown syntax: heading hashes, list bullets, emphasis markers, links -> text, code ticks.
    public static func stripMarkdown(_ text: String) -> String {
        text.components(separatedBy: .newlines).map { line -> String in
            var l = line
            // heading marker only when followed by whitespace: "# Title" -> "Title", "#shorts" unchanged
            if let r = l.range(of: "^#{1,6}\\s+", options: .regularExpression) { l.removeSubrange(r) }
            let trimmed = l.trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix("- ") || trimmed.hasPrefix("* ") || trimmed.hasPrefix("+ ") { l = String(trimmed.dropFirst(2)) }
            if trimmed.hasPrefix("> ") { l = String(trimmed.dropFirst(2)) }
            // [text](url) -> text
            while let open = l.range(of: "["), let mid = l.range(of: "](", range: open.upperBound..<l.endIndex),
                  let close = l.range(of: ")", range: mid.upperBound..<l.endIndex) {
                let inner = l[open.upperBound..<mid.lowerBound]
                l.replaceSubrange(open.lowerBound..<close.upperBound, with: inner)
            }
            // emphasis/code markers, except runs sitting between two letters/digits ("snake_case", "5*3")
            l = l.replacingOccurrences(of: "(?<![\\p{L}\\p{N}])[*_`]+|[*_`]+(?![\\p{L}\\p{N}])", with: "", options: .regularExpression)
            return l
        }.joined(separator: "\n")
    }

    /// Word index for a token cursor (clamped). Cursor == tokens.count maps to words.count (past the end).
    public func wordIndex(forTokenCursor cursor: Int) -> Int {
        if cursor >= tokens.count { return words.count }
        return tokenWord[max(0, cursor)]
    }

    /// The first token index belonging to word `w` (or tokens.count if none at/after w).
    public func tokenCursor(forWord w: Int) -> Int {
        tokenWord.firstIndex(where: { $0 >= w }) ?? tokens.count
    }
}
