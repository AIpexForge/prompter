import XCTest
@testable import PrompterCore

final class TokenSimilarityTests: XCTestCase {
    func testExact() { XCTAssertEqual(TokenSimilarity.similarity("ship", "ship"), 1) }
    func testPrefix() { XCTAssertEqual(TokenSimilarity.similarity("ship", "shipping"), 0.9) }
    func testEditDistance() {
        XCTAssertTrue(TokenSimilarity.isMatch("recognise", "recognize"))
        XCTAssertTrue(TokenSimilarity.isMatch("teleprompter", "teleprompters"))
        XCTAssertFalse(TokenSimilarity.isMatch("camera", "banana"))
    }
    func testShortWordsMustBeExact() {
        XCTAssertFalse(TokenSimilarity.isMatch("the", "they"))
        XCTAssertFalse(TokenSimilarity.isMatch("a", "i"))
        XCTAssertTrue(TokenSimilarity.isMatch("to", "to"))
    }
    func testLevenshtein() {
        XCTAssertEqual(TokenSimilarity.levenshtein(Array("kitten"), Array("sitting")), 3)
        XCTAssertEqual(TokenSimilarity.levenshtein(Array(""), Array("abc")), 3)
    }
}
