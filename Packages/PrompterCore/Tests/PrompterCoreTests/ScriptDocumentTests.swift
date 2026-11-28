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
    func testMarkdownKeepsSymbolsInsideWords() {
        XCTAssertEqual(ScriptDocument(text: "snake_case").words.map(\.display), ["snake_case"])
        XCTAssertEqual(ScriptDocument(text: "5*3").words.map(\.display), ["5*3"])
        XCTAssertEqual(ScriptDocument(text: "#shorts").words.map(\.display), ["#shorts"])
        XCTAssertEqual(ScriptDocument(text: "**bold**,").words.map(\.display), ["bold,"])
        XCTAssertEqual(ScriptDocument(text: "_it_").words.map(\.display), ["it"])
    }
    func testHashtagsAndEmojiAreShownButNotSpoken() {
        let d = ScriptDocument(text: "Follow for more! #shorts #buildinpublic \u{1F680} #1 tip")
        XCTAssertEqual(d.words.map(\.display), ["Follow", "for", "more!", "#shorts", "#buildinpublic", "\u{1F680}", "#1", "tip"])
        XCTAssertEqual(d.tokens, ["follow", "for", "more", "one", "tip"])   // "#1" is read as "one"
    }
}
