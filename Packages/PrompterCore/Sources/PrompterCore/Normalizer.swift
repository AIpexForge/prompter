import Foundation

/// Turns display words into comparable "spoken" tokens. Pure and deterministic.
public enum Normalizer {
    private static let ones = ["zero", "one", "two", "three", "four", "five", "six", "seven", "eight", "nine",
                               "ten", "eleven", "twelve", "thirteen", "fourteen", "fifteen", "sixteen",
                               "seventeen", "eighteen", "nineteen"]
    private static let tens = ["", "", "twenty", "thirty", "forty", "fifty", "sixty", "seventy", "eighty", "ninety"]

    /// Spoken words for 0...9999. Years 1100...2099 (except x000 and 2000...2009) read as two pairs ("twenty twenty six").
    public static func spokenNumber(_ n: Int) -> [String] {
        precondition(n >= 0 && n <= 9999)
        if n >= 1100 && n <= 2099 && n % 1000 != 0 && !(2000...2009).contains(n) {
            let hi = n / 100, lo = n % 100
            let loWords: [String] = lo == 0 ? ["hundred"] : (lo < 10 ? ["oh"] + spokenNumber(lo) : spokenNumber(lo))
            return spokenNumber(hi) + loWords
        }
        if n < 20 { return [ones[n]] }
        if n < 100 { return n % 10 == 0 ? [tens[n / 10]] : [tens[n / 10], ones[n % 10]] }
        if n < 1000 {
            let rest = n % 100
            return [ones[n / 100], "hundred"] + (rest == 0 ? [] : spokenNumber(rest))
        }
        let rest = n % 1000
        return spokenNumber(n / 1000) + ["thousand"] + (rest == 0 ? [] : spokenNumber(rest))
    }

    /// Normalizes one raw word (as written or as recognized) into zero or more spoken tokens.
    public static func tokens(for raw: String) -> [String] {
        var s = raw.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: Locale(identifier: "en_US"))
        s = s.lowercased()
        s = s.replacingOccurrences(of: "'", with: "").replacingOccurrences(of: "\u{2019}", with: "")
        var out: [String] = []
        var suffixWords: [String] = []
        if s.hasPrefix("$") { suffixWords.append("dollars"); s.removeFirst() }
        if s.hasSuffix("%") { suffixWords.insert("percent", at: 0); s.removeLast() }
        if s == "&" { return ["and"] }
        if s == "+" { return ["plus"] }
        // split on anything that is not a letter or digit
        let pieces = s.split(whereSeparator: { !($0.isLetter || $0.isNumber) }).map(String.init)
        for p in pieces {
            if let n = Int(p), n <= 9999, p.allSatisfy(\.isNumber) {
                out += spokenNumber(n)
            } else if let ordinal = ordinalDigits(p) {
                out += ordinal
            } else {
                out.append(p)
            }
        }
        if out.isEmpty { return [] }
        return out + suffixWords
    }

    /// "1st" -> ["first"], "2nd" -> ["second"], "3rd" -> ["third"], "4th" -> ["fourth"] (1...20 only), else nil.
    static func ordinalDigits(_ p: String) -> [String]? {
        let map = ["1st": "first", "2nd": "second", "3rd": "third", "4th": "fourth", "5th": "fifth", "6th": "sixth",
                   "7th": "seventh", "8th": "eighth", "9th": "ninth", "10th": "tenth"]
        return map[p].map { [$0] }
    }

    /// Normalizes a recognized transcript string into spoken tokens.
    public static func transcriptTokens(_ text: String) -> [String] {
        text.split(whereSeparator: { $0.isWhitespace }).flatMap { tokens(for: String($0)) }
    }
}
