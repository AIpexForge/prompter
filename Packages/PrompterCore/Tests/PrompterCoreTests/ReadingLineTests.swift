import XCTest
@testable import PrompterCore

/// "It should auto scroll so the top line is the line I need to read": the row of the current word is pinned to
/// the top of the script area.
final class ReadingLineTests: XCTestCase {
    /// Ten 40-wide words in a 100-wide column: two per row, rows 25 apart (20 high + 5 line spacing).
    private let placement = FlowMath.place(widths: Array(repeating: 40, count: 10), rowHeight: 20, maxWidth: 100,
                                           spacing: 10, lineSpacing: 5)

    // MARK: Which word is pinned

    func testTheCurrentWordIsPinned() {
        XCTAssertEqual(ReadingLine.pinnedWord(current: 0, wordCount: 10), 0)   // the first word too
        XCTAssertEqual(ReadingLine.pinnedWord(current: 7, wordCount: 10), 7)
    }

    func testAFinishedScriptKeepsItsLastWordPinned() {
        XCTAssertEqual(ReadingLine.pinnedWord(current: nil, wordCount: 10), 9)
    }

    func testAnEmptyScriptPinsNothing() {
        XCTAssertNil(ReadingLine.pinnedWord(current: nil, wordCount: 0))
        XCTAssertNil(ReadingLine.pinnedWord(current: 0, wordCount: 0))
    }

    func testAWordPastTheEndIsClampedToTheLastWord() {
        XCTAssertEqual(ReadingLine.pinnedWord(current: 12, wordCount: 10), 9)
        XCTAssertEqual(ReadingLine.pinnedWord(current: -3, wordCount: 10), 0)
    }

    // MARK: Which row is the top row

    func testEveryWordOfARowPinsThatRowsTop() {
        // Words 4 and 5 share the third row: both scroll the content to that row's top.
        XCTAssertEqual(ReadingLine.offset(pinning: 4, y: placement.y), 50)
        XCTAssertEqual(ReadingLine.offset(pinning: 5, y: placement.y), 50)
        XCTAssertEqual(ReadingLine.rowStart(of: 4, y: placement.y), 4)
        XCTAssertEqual(ReadingLine.rowStart(of: 5, y: placement.y), 4)
    }

    func testTheFirstRowIsPinnedWithoutScrolling() {
        XCTAssertEqual(ReadingLine.offset(pinning: 0, y: placement.y), 0)
        XCTAssertEqual(ReadingLine.offset(pinning: 1, y: placement.y), 0)
        XCTAssertEqual(ReadingLine.rowStart(of: 1, y: placement.y), 0)
    }

    func testOneLongParagraphScrollsARowAtATime() {
        // Reading on, the offset never goes back and steps by exactly one row when the row changes.
        let offsets = (0..<10).map { ReadingLine.offset(pinning: $0, y: placement.y) }
        XCTAssertEqual(offsets, [0, 0, 25, 25, 50, 50, 75, 75, 100, 100])
    }

    func testANudgeBackPinsTheEarlierRow() {
        XCTAssertEqual(ReadingLine.offset(pinning: 8, y: placement.y), 100)
        XCTAssertEqual(ReadingLine.offset(pinning: 0, y: placement.y), 0)   // Restart Script: back to the top
    }

    func testAWordOutsideThePlacementPinsNothingNew() {
        XCTAssertEqual(ReadingLine.offset(pinning: 99, y: placement.y), 100)   // clamped to the last row
        XCTAssertEqual(ReadingLine.offset(pinning: 0, y: []), 0)
        XCTAssertEqual(ReadingLine.rowStart(of: 0, y: []), 0)
    }

    // MARK: Room below the script

    func testTheLastRowCanReachTheTop() {
        // A scroll view cannot scroll past (content height - viewport height). With the padding below the script,
        // that limit is exactly the last row's top, for a tall and for a short viewport.
        for viewport in [160.0, 60.0, 400.0] {
            let padding = ReadingLine.bottomPadding(viewportHeight: viewport, rowHeight: 20)
            let content = placement.height + padding
            let limit = ReadingLine.maxOffset(contentHeight: content, viewportHeight: viewport)
            XCTAssertEqual(limit, ReadingLine.offset(pinning: 9, y: placement.y), "viewport \(viewport)")
        }
    }

    func testNoPaddingIsNeededWhenARowFillsTheViewport() {
        XCTAssertEqual(ReadingLine.bottomPadding(viewportHeight: 20, rowHeight: 20), 0)
        XCTAssertEqual(ReadingLine.bottomPadding(viewportHeight: 10, rowHeight: 20), 0)
        XCTAssertEqual(ReadingLine.maxOffset(contentHeight: 50, viewportHeight: 80), 0)   // short script: nothing to scroll
    }

    func testThePinnedRowSitsBelowTheGripStrip() {
        // The script area starts below the 18 pt drag strip at the top of the panel, so the pinned row is not clipped.
        XCTAssertEqual(ReadingLine.topInset, 18)
        XCTAssertEqual(ReadingLine.viewportHeight(panelHeight: 160), 142)
        XCTAssertEqual(ReadingLine.viewportHeight(panelHeight: 10), 0)
    }
}
