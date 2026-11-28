import XCTest
@testable import PrompterCore

final class AlignerTests: XCTestCase {
    let script = ScriptDocument(text: """
    Today I want to show you how I built a free teleprompter for my Mac. \
    It follows my voice, highlights the next few words, and pauses when I pause. \
    Everything runs on device with no cloud at all.
    """).tokens
    let aligner = Aligner()
    func tok(_ s: String) -> [String] { Normalizer.transcriptTokens(s) }

    func testExactReadingAdvances() {
        let r = aligner.align(script: script, cursor: 0, hypothesis: tok("today i want to show"))
        XCTAssertEqual(r?.cursor, 5)
    }
    func testMisrecognitionsTolerated() {
        // "teleprompters" for "teleprompter"; last word "max" for "mac" is unmatched -> cursor waits on "mac"
        let r = aligner.align(script: script, cursor: 9, hypothesis: tok("built a free teleprompters for my max"))
        XCTAssertEqual(r?.cursor, 14)
    }
    func testSkippedWords() {
        // skips "how I built a"
        let r = aligner.align(script: script, cursor: 5, hypothesis: tok("you free teleprompter for"))
        XCTAssertEqual(r?.cursor, 13)
    }
    func testFillerWords() {
        let r = aligner.align(script: script, cursor: 15, hypothesis: tok("um it follows uh my voice"))
        XCTAssertEqual(r?.cursor, 19)
    }
    func testNoiseDoesNotMove() {
        XCTAssertNil(aligner.align(script: script, cursor: 5, hypothesis: tok("okay")))
        XCTAssertNil(aligner.align(script: script, cursor: 5, hypothesis: tok("the the a")))
    }
    func testRetakeJumpsBackWithThreeConsecutive() {
        // At cursor 25 ("and"), George restarts "it follows my voice"
        let r = aligner.align(script: script, cursor: 25, hypothesis: tok("it follows my voice"))
        XCTAssertEqual(r?.cursor, 19)
    }
    func testWeakBackwardMatchIgnored() {
        XCTAssertNil(aligner.align(script: script, cursor: 25, hypothesis: tok("my voice")))
    }
    func testRewriteWithBrokenRunDoesNotGoBack() {
        // recognizer rewrote "show" as "so": the run ending at "you" is only 1 long
        XCTAssertNil(aligner.align(script: script, cursor: 7, hypothesis: tok("today i want to so you")))
    }
    func testRepeatedPhrasePrefersNearest() {
        // "i" occurs at 1, 7 and 27; "pauses when i pause" must land right after "pause" (28)
        let r = aligner.align(script: script, cursor: 27, hypothesis: tok("pauses when i pause"))
        XCTAssertEqual(r?.cursor, 29)
    }
    func testFarJumpNeedsThreeMatches() {
        XCTAssertNil(aligner.align(script: script, cursor: 0, hypothesis: tok("no cloud")))
        XCTAssertNotNil(aligner.align(script: script, cursor: 0, hypothesis: tok("with no cloud at all")))
    }
    func testIdempotent() {
        let h = tok("today i want to show")
        let r1 = aligner.align(script: script, cursor: 0, hypothesis: h)!
        let r2 = aligner.align(script: script, cursor: r1.cursor, hypothesis: h)
        XCTAssertEqual(r2?.cursor ?? r1.cursor, r1.cursor)
    }
    func testSingleUniqueLongWord() {
        // "teleprompter" (12 chars) unique in window
        let r = aligner.align(script: script, cursor: 11, hypothesis: tok("teleprompter"))
        XCTAssertEqual(r?.cursor, 12)
    }
    func testOldTokensOnlyGiveContext() {
        // All six tokens were already used: nothing new, so no result at all.
        XCTAssertNil(aligner.align(script: script, cursor: 0, hypothesis: tok("today i want to show"), newTokens: 0))
        // One new token ("show"): the candidate must end on it.
        let r = aligner.align(script: script, cursor: 4, hypothesis: tok("today i want to show"), newTokens: 1)
        XCTAssertEqual(r?.cursor, 5)
        XCTAssertEqual(r?.unusedTail, 0)
    }
    func testNewestTokenUnmatchedLeavesItUnused() {
        let r = aligner.align(script: script, cursor: 9, hypothesis: tok("built a free teleprompters for my max"))
        XCTAssertEqual(r?.unusedTail, 1)
        // With a single new token the one-before-newest row is not allowed.
        XCTAssertNil(aligner.align(script: script, cursor: 9, hypothesis: tok("built a free teleprompters for my max"),
                                   newTokens: 1))
    }
    func testRetakeRunMustBeNewlySpoken() {
        // "it follows my voice" is old context; only "voice" is new: not a re-take.
        XCTAssertNil(aligner.align(script: script, cursor: 25, hypothesis: tok("it follows my voice"), newTokens: 1))
        XCTAssertEqual(aligner.align(script: script, cursor: 25, hypothesis: tok("it follows my voice"), newTokens: 3)?.cursor, 19)
    }
    func testRepeatedPhraseAheadLandsOnTheNearestCopy() {
        let s = ScriptDocument(text: "Start now. Ship it every day. Then rest and ship it every day again until done.").tokens
        // "ship it every day" is at 2...5 and at 9...12
        XCTAssertEqual(aligner.align(script: s, cursor: 2, hypothesis: tok("ship it every day"))?.cursor, 6)
        XCTAssertEqual(aligner.align(script: s, cursor: 8, hypothesis: tok("and ship it every day"))?.cursor, 13)
    }
    func testLoneNextExpectedWordAdvances() {
        // No context at all (script start, or after a manual move): the very next script word, heard alone, moves on.
        XCTAssertEqual(aligner.align(script: script, cursor: 0, hypothesis: tok("today"))?.cursor, 1)
        XCTAssertEqual(aligner.align(script: script, cursor: 1, hypothesis: tok("i"))?.cursor, 2)
        // ...but only the expected word: a lone word further ahead, or an old token, does not.
        XCTAssertNil(aligner.align(script: script, cursor: 0, hypothesis: tok("want")))
        XCTAssertNil(aligner.align(script: script, cursor: 1, hypothesis: tok("i"), newTokens: 0))
        // The newest token must be the expected word (not an older context token).
        XCTAssertNil(aligner.align(script: script, cursor: 1, hypothesis: tok("i zebra"), newTokens: 1))
    }
    func testCursorAtEndStaysPut() {
        let r = aligner.align(script: script, cursor: script.count, hypothesis: tok("no cloud at all"))
        XCTAssertEqual(r?.cursor ?? script.count, script.count)
        XCTAssertNil(aligner.align(script: [], cursor: 0, hypothesis: tok("anything")))
        XCTAssertNil(aligner.align(script: script, cursor: 0, hypothesis: []))
    }
}
