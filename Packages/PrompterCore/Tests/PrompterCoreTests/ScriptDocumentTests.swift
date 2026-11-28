import XCTest
@testable import PrompterCore

final class ScriptDocumentTests: XCTestCase {
    func testWordsAndTokens() {
        let d = ScriptDocument(text: "Ship 3 apps — fast.\nThen rest")
        XCTAssertEqual(d.words.map(\.display), ["Ship", "3", "apps", "—", "fast.", "Then", "rest"])
        XCTAssertEqual(d.tokens, ["ship", "three", "apps", "fast", "then", "rest"])
        XCTAssertEqual(d.tokenWord, [0, 1, 2, 4, 5, 6])
        XCTAssertEqual(d.words[5].lineIndex, 1)
    }
    func testMultiTokenWord() {
        let d = ScriptDocument(text: "In 2026 we")
        XCTAssertEqual(d.tokens, ["in", "twenty", "twenty", "six", "we"])
        XCTAssertEqual(d.wordIndex(forTokenCursor: 3), 1)
        XCTAssertEqual(d.tokenCursor(forWord: 2), 4)
        XCTAssertEqual(d.wordIndex(forTokenCursor: 5), 3) // past end
    }
    func testMarkdownStripped() {
        let d = ScriptDocument(text: "# Title\n- **Bold** and [link](https://x.y) `code`")
        XCTAssertEqual(d.words.map(\.display), ["Title", "Bold", "and", "link", "code"])
    }
}
