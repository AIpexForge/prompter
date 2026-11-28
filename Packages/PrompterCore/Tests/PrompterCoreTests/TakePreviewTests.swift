import Foundation
import XCTest
@testable import PrompterCore

final class TakePreviewTests: XCTestCase {
    let take = URL(fileURLWithPath: "/Users/g/Movies/Prompter/2026-11-28 14.03.12.mov")

    func testVerticalCopyNameSitsNextToTheTake() {
        XCTAssertEqual(FileNaming.verticalURL(for: take).path, "/Users/g/Movies/Prompter/2026-11-28 14.03.12-vertical.mov")
        let second = URL(fileURLWithPath: "/m/2026-11-28 14.03.12 (2).mov")
        XCTAssertEqual(FileNaming.verticalURL(for: second).lastPathComponent, "2026-11-28 14.03.12 (2)-vertical.mov")
    }

    func testPlaysTheVerticalCopyOnlyOnceItsExportFinished() {
        let vertical = FileNaming.verticalURL(for: take)
        XCTAssertEqual(TakePreview.fileToPlay(take: take, finishedVertical: vertical, exists: { _ in true }), vertical)
        // Export still running (or failed): the half-written copy may exist on disk, but the original plays.
        XCTAssertEqual(TakePreview.fileToPlay(take: take, finishedVertical: nil, exists: { _ in true }), take)
        // The copy was deleted after the export.
        XCTAssertEqual(TakePreview.fileToPlay(take: take, finishedVertical: vertical, exists: { $0 == self.take }), take)
    }

    func testAutoOpensOnlyForTheNewestTakeWhenIdleAndEnabled() {
        let older = URL(fileURLWithPath: "/m/older.mov")
        XCTAssertTrue(TakePreview.shouldAutoOpen(take: take, latestTake: take, enabled: true, busy: false))
        XCTAssertFalse(TakePreview.shouldAutoOpen(take: take, latestTake: take, enabled: false, busy: false))
        // Recording or counting down again: never pop a player over the next take.
        XCTAssertFalse(TakePreview.shouldAutoOpen(take: take, latestTake: take, enabled: true, busy: true))
        // A slow vertical export of an older take finished after a newer take was saved.
        XCTAssertFalse(TakePreview.shouldAutoOpen(take: older, latestTake: take, enabled: true, busy: false))
        // George already opened the preview while the vertical copy was exporting: leave his player alone.
        XCTAssertFalse(TakePreview.shouldAutoOpen(take: take, latestTake: take, enabled: true, busy: false, previewOpen: true))
    }
}
