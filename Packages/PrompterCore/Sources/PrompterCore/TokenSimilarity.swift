/// Similarity between two normalized tokens, 0...1.
public enum TokenSimilarity {
    public static let matchThreshold = 0.75

    public static func similarity(_ a: String, _ b: String) -> Double {
        if a == b { return 1 }
        if a.isEmpty || b.isEmpty { return 0 }
        let (short, long) = a.count <= b.count ? (a, b) : (b, a)
        if short.count <= 3 { return 0 }                // short words must match exactly
        if short.count >= 4 && long.hasPrefix(short) { return 0.9 }
        let d = levenshtein(Array(a), Array(b))
        return 1 - Double(d) / Double(max(a.count, b.count))
    }

    public static func isMatch(_ a: String, _ b: String) -> Bool { similarity(a, b) >= matchThreshold }

    static func levenshtein(_ a: [Character], _ b: [Character]) -> Int {
        if a.isEmpty { return b.count }
        if b.isEmpty { return a.count }
        var prev = Array(0...b.count)
        var cur = [Int](repeating: 0, count: b.count + 1)
        for i in 1...a.count {
            cur[0] = i
            for j in 1...b.count {
                cur[j] = min(prev[j] + 1, cur[j - 1] + 1, prev[j - 1] + (a[i - 1] == b[j - 1] ? 0 : 1))
            }
            swap(&prev, &cur)
        }
        return prev[b.count]
    }
}
