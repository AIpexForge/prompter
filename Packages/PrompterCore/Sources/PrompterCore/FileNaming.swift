import Foundation

/// File names for takes: "2026-11-28 14.03.12.mov" and "2026-11-28 14.03.12-vertical.mov".
public enum FileNaming {
    public static func takeBaseName(for date: Date, timeZone: TimeZone = .current) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = timeZone
        f.dateFormat = "yyyy-MM-dd HH.mm.ss"
        return f.string(from: date)
    }

    /// The 9:16 copy of a take, next to it: "<take name>-vertical.mov".
    public static func verticalURL(for take: URL) -> URL {
        take.deletingLastPathComponent()
            .appendingPathComponent(take.deletingPathExtension().lastPathComponent + "-vertical.mov")
    }

    /// Returns a URL in `folder` that does not exist yet, appending " (2)", " (3)"... if needed.
    public static func uniqueURL(in folder: URL, base: String, suffix: String = "", ext: String = "mov",
                                 exists: (URL) -> Bool = { FileManager.default.fileExists(atPath: $0.path) }) -> URL {
        var n = 1
        while true {
            let name = n == 1 ? "\(base)\(suffix).\(ext)" : "\(base) (\(n))\(suffix).\(ext)"
            let url = folder.appendingPathComponent(name)
            if !exists(url) { return url }
            n += 1
        }
    }
}
