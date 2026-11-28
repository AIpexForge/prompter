import XCTest

/// Guards the crash of 2026-11-28 (abort right after Stop, when the take preview opened). SwiftUI's `VideoPlayer`
/// lives in the `_AVKit_SwiftUI` overlay, and its view is a subclass of AVKit's `AVPlayerView`. An app that uses
/// nothing else from AVKit ends up without AVKit.framework loaded (the linker drops it: no symbol is used), so the
/// first `VideoPlayer` aborts with "failed to demangle superclass of VideoPlayerView". It only happens outside the
/// debugger. The app plays takes with AppKit's `AVPlayerView` instead and links AVKit explicitly.
final class AVKitGuardTests: XCTestCase {
    /// Returns "file:line problem" for every Swift file under `dirs` that uses SwiftUI's `VideoPlayer` or imports
    /// AVKit together with SwiftUI (that pair is what brings in `_AVKit_SwiftUI`), and how many files import AVKit.
    static func scan(root: URL, dirs: [String]) throws -> (hits: [String], files: Int, avKitFiles: Int) {
        var hits: [String] = []
        var files = 0, avKitFiles = 0
        for dir in dirs {
            let base = root.appendingPathComponent(dir)
            guard let e = FileManager.default.enumerator(at: base, includingPropertiesForKeys: nil) else { continue }
            for case let url as URL in e where url.pathExtension == "swift" {
                files += 1
                var imports: Set<String> = []
                for (n, line) in try String(contentsOf: url, encoding: .utf8).components(separatedBy: "\n").enumerated() {
                    let code = line.components(separatedBy: "//").first ?? ""
                    if let module = importedModule(code) { imports.insert(module) }
                    if uses("VideoPlayer", in: code) { hits.append("\(url.lastPathComponent):\(n + 1) VideoPlayer") }
                }
                if imports.contains("AVKit") { avKitFiles += 1 }
                if imports.contains("_AVKit_SwiftUI") || (imports.contains("AVKit") && imports.contains("SwiftUI")) {
                    hits.append("\(url.lastPathComponent) imports AVKit with SwiftUI")
                }
            }
        }
        return (hits.sorted(), files, avKitFiles)
    }

    /// The module of an import line, else nil: "@preconcurrency import AVFoundation" -> "AVFoundation",
    /// "import struct AVKit.AVPlayerViewControlsStyle;" -> "AVKit".
    static func importedModule(_ code: String) -> String? {
        var words = code.split(whereSeparator: { $0 == " " || $0 == "\t" || $0 == ";" }).map(String.init)
        guard let i = words.firstIndex(of: "import"), words[..<i].allSatisfy({ $0.hasPrefix("@") }) else { return nil }
        words.removeFirst(i + 1)
        let kinds: Set<String> = ["struct", "class", "enum", "protocol", "typealias", "func", "var", "let"]
        if let first = words.first, kinds.contains(first) { words.removeFirst() }
        return words.first?.split(separator: ".").first.map(String.init)
    }

    /// True when `name` appears in `code` as a whole identifier ("VideoPlayer(…)", not "TakeVideoPlayer" or
    /// "VideoPlayerBar").
    static func uses(_ name: String, in code: String) -> Bool {
        func isIdentifier(_ c: Character?) -> Bool { c.map { $0.isLetter || $0.isNumber || $0 == "_" } ?? false }
        var from = code.startIndex
        while let r = code.range(of: name, range: from..<code.endIndex) {
            let before = r.lowerBound == code.startIndex ? nil : code[code.index(before: r.lowerBound)]
            let after = r.upperBound == code.endIndex ? nil : code[r.upperBound]
            if !isIdentifier(before), !isIdentifier(after) { return true }
            from = r.upperBound
        }
        return false
    }

    private var root: URL { URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent() }

    func testAppDoesNotUseTheSwiftUIVideoPlayer() throws {
        let result = try Self.scan(root: root, dirs: ["Prompter"])
        XCTAssertGreaterThan(result.files, 0, "No Swift files found under Prompter: the guard is not looking at the sources")
        XCTAssertEqual(result.hits, [], "Use AVPlayerView (TakePlayerNSView), not SwiftUI VideoPlayer: \(result.hits)")
    }

    /// The take player needs AVKit loaded at runtime, so the target must link it by name, not by auto-linking alone.
    func testAVKitIsLinkedExplicitly() throws {
        let result = try Self.scan(root: root, dirs: ["Prompter"])
        XCTAssertGreaterThan(result.avKitFiles, 0, "No app file imports AVKit: has the take player moved?")
        let project = try String(contentsOf: root.appendingPathComponent("project.yml"), encoding: .utf8)
        XCTAssertTrue(Self.linksAVKit(projectYAML: project), "project.yml must list `sdk: AVKit.framework` for the app target")
    }

    /// True when a line of the XcodeGen project that is not a comment lists AVKit.framework as an SDK dependency.
    static func linksAVKit(projectYAML: String) -> Bool {
        projectYAML.components(separatedBy: "\n").contains { line in
            let code = (line.components(separatedBy: "#").first ?? "").trimmingCharacters(in: .whitespaces)
            return code.hasSuffix("sdk: AVKit.framework")
        }
    }

    /// The guard must catch `VideoPlayer` and the AVKit + SwiftUI import pair, and allow an AppKit-only AVKit file,
    /// longer names and comments.
    func testGuardCatchesVideoPlayerAndTheImportPair() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("prompter-avkit-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir.appendingPathComponent("Src"), withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let bad = """
        @preconcurrency import AVFoundation
        import AVKit
        import SwiftUI
        struct Sheet: View { var body: some View { VideoPlayer(player: nil) } }
        """
        let good = """
        import AppKit
        import AVKit
        // SwiftUI VideoPlayer(player:) is not used here
        final class Host: NSView { let view = AVPlayerView(); let bar = TakeVideoPlayerBar() }
        """
        // Other spellings of the same imports are caught too.
        let sly = """
        import struct AVKit.AVPlayerViewControlsStyle;
        import SwiftUI;
        """
        try bad.write(to: dir.appendingPathComponent("Src/Bad.swift"), atomically: true, encoding: .utf8)
        try good.write(to: dir.appendingPathComponent("Src/Good.swift"), atomically: true, encoding: .utf8)
        try sly.write(to: dir.appendingPathComponent("Src/Sly.swift"), atomically: true, encoding: .utf8)
        let result = try Self.scan(root: dir, dirs: ["Src"])
        XCTAssertEqual(result.files, 3)
        XCTAssertEqual(result.avKitFiles, 3)
        XCTAssertEqual(result.hits, ["Bad.swift imports AVKit with SwiftUI", "Bad.swift:4 VideoPlayer",
                                     "Sly.swift imports AVKit with SwiftUI"])
    }

    func testACommentedOutLinkLineDoesNotCount() {
        XCTAssertTrue(Self.linksAVKit(projectYAML: "    dependencies:\n      - sdk: AVKit.framework\n"))
        XCTAssertFalse(Self.linksAVKit(projectYAML: "    dependencies:\n      # - sdk: AVKit.framework\n"))
        XCTAssertFalse(Self.linksAVKit(projectYAML: "    dependencies:\n      - package: PrompterCore\n"))
    }
}
