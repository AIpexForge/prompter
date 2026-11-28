import XCTest

/// Guards the "local only" rule: no networking APIs or web URLs in app or core sources.
final class NoNetworkTests: XCTestCase {
    /// Web URL schemes are listed without the slashes: the comment stripping below cuts a line at its first
    /// "//", which is also where "https://" ends, so a check for the full "https://" could never match.
    static let banned = ["URLSession", "URLRequest", "NSURLConnection", "NWConnection", "NWListener", "NWBrowser",
                         "NWPathMonitor", "CFSocket", "CFStream", "CFNetwork", "WKWebView", "import Network",
                         "http:", "https:"]

    /// Returns "file:line banned-word" for every hit in the Swift files under `dirs`, and how many files it read.
    static func scan(root: URL, dirs: [String]) throws -> (hits: [String], files: Int) {
        var hits: [String] = []
        var files = 0
        for dir in dirs {
            let base = root.appendingPathComponent(dir)
            guard let e = FileManager.default.enumerator(at: base, includingPropertiesForKeys: nil) else { continue }
            for case let url as URL in e where url.pathExtension == "swift" {
                files += 1
                for (n, line) in try String(contentsOf: url, encoding: .utf8).components(separatedBy: "\n").enumerated() {
                    let code = line.components(separatedBy: "//").first ?? ""
                    for b in banned where code.contains(b) { hits.append("\(url.lastPathComponent):\(n + 1) \(b)") }
                }
            }
        }
        return (hits, files)
    }

    func testSourcesContainNoNetworking() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        for dir in ["Prompter", "Packages/PrompterCore/Sources"] {
            let result = try Self.scan(root: root, dirs: [dir])
            XCTAssertGreaterThan(result.files, 0, "No Swift files found under \(dir): the guard is not looking at the sources")
            XCTAssertEqual(result.hits, [], "Networking found: \(result.hits)")
        }
    }

    /// The guard must catch a web URL in code, and must allow a comment and the System Settings link.
    func testGuardCatchesAWebURLButNotACommentOrSettingsLink() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("prompter-guard-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir.appendingPathComponent("Src"), withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let scheme = "https" + ":" + "//"
        let source = """
        let a = URL(string: "\(scheme)example.com/x")
        let b = "x-apple.systempreferences:com.apple.preference.security?Privacy_Camera"
        // docs: \(scheme)developer.apple.com
        """
        try source.write(to: dir.appendingPathComponent("Src/Sample.swift"), atomically: true, encoding: .utf8)
        let result = try Self.scan(root: dir, dirs: ["Src"])
        XCTAssertEqual(result.files, 1)
        XCTAssertEqual(result.hits, ["Sample.swift:1 https:"])
    }
}
