import XCTest
@testable import PrompterCore

final class NormalizerTests: XCTestCase {
    func testLowercasesAndStripsPunctuation() {
        XCTAssertEqual(Normalizer.tokens(for: "Hello,"), ["hello"])
        XCTAssertEqual(Normalizer.tokens(for: "\"Ship!\""), ["ship"])
    }
    func testApostrophesRemoved() {
        XCTAssertEqual(Normalizer.tokens(for: "Don't"), ["dont"])
        XCTAssertEqual(Normalizer.tokens(for: "it\u{2019}s"), ["its"])
    }
    func testHyphenSplits() {
        XCTAssertEqual(Normalizer.tokens(for: "on-device"), ["on", "device"])
    }
    func testDiacriticsFolded() {
        XCTAssertEqual(Normalizer.tokens(for: "Café"), ["cafe"])
    }
    func testNumbers() {
        XCTAssertEqual(Normalizer.tokens(for: "3"), ["three"])
        XCTAssertEqual(Normalizer.tokens(for: "30"), ["thirty"])
        XCTAssertEqual(Normalizer.tokens(for: "42"), ["forty", "two"])
        XCTAssertEqual(Normalizer.tokens(for: "100"), ["one", "hundred"])
        XCTAssertEqual(Normalizer.tokens(for: "2026"), ["twenty", "twenty", "six"])
        XCTAssertEqual(Normalizer.tokens(for: "2005"), ["two", "thousand", "five"])
        XCTAssertEqual(Normalizer.tokens(for: "1905"), ["nineteen", "oh", "five"])
        XCTAssertEqual(Normalizer.tokens(for: "1st"), ["first"])
    }
    func testSymbols() {
        XCTAssertEqual(Normalizer.tokens(for: "50%"), ["fifty", "percent"])
        XCTAssertEqual(Normalizer.tokens(for: "$5"), ["five", "dollars"])
        XCTAssertEqual(Normalizer.tokens(for: "&"), ["and"])
    }
    func testPunctuationOnlyIsEmpty() {
        XCTAssertEqual(Normalizer.tokens(for: "—"), [])
        XCTAssertEqual(Normalizer.tokens(for: "..."), [])
    }
    func testTranscriptTokens() {
        XCTAssertEqual(Normalizer.transcriptTokens("I shipped 3 apps"), ["i", "shipped", "three", "apps"])
    }
}
