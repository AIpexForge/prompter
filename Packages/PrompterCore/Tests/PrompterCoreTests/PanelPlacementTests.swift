#if canImport(CoreGraphics)
import CoreGraphics
#endif
import Foundation
import XCTest
@testable import PrompterCore

final class PanelPlacementTests: XCTestCase {
    // AppKit coordinates: origin bottom-left, y up. Built-in 1512x982 at the origin, an external display to its right.
    let builtIn = DisplayInfo(id: "1", name: "Built-in Retina Display", frame: CGRect(x: 0, y: 0, width: 1512, height: 982))
    let external = DisplayInfo(id: "2", name: "LG UltraFine", frame: CGRect(x: 1512, y: 0, width: 2560, height: 1440))

    func testRoundTripOnTheSameDisplay() throws {
        let frame = CGRect(x: 300, y: 500, width: 600, height: 200)
        let saved = try XCTUnwrap(PanelPlacement.save(frame, displays: [builtIn, external]))
        XCTAssertEqual(saved.displayID, "1")
        XCTAssertEqual(PanelPlacement.restore(saved, displays: [builtIn, external]), frame)
    }

    func testOverTheMenuBarAndNotchIsKept() throws {
        // Top edge at the very top of the display: over the menu bar / notch area. Must not be pushed down.
        let frame = CGRect(x: 456, y: 982 - 160, width: 600, height: 160)
        let saved = try XCTUnwrap(PanelPlacement.save(frame, displays: [builtIn]))
        XCTAssertEqual(PanelPlacement.restore(saved, displays: [builtIn]), frame)
    }

    func testRestoresOntoTheSecondDisplayEvenWhenItMovedInTheArrangement() throws {
        let frame = CGRect(x: 2000, y: 900, width: 520, height: 160)
        let saved = try XCTUnwrap(PanelPlacement.save(frame, displays: [builtIn, external]))
        XCTAssertEqual(saved.displayID, "2")
        // The external display is now arranged on the left of the built-in one.
        let movedExternal = DisplayInfo(id: "2", name: "LG UltraFine", frame: CGRect(x: -2560, y: 0, width: 2560, height: 1440))
        XCTAssertEqual(PanelPlacement.restore(saved, displays: [builtIn, movedExternal]),
                       CGRect(x: -2560 + 488, y: 900, width: 520, height: 160))
    }

    func testSavedDisplayGoneMeansNoFrame() throws {
        let saved = try XCTUnwrap(PanelPlacement.save(CGRect(x: 2000, y: 900, width: 520, height: 160),
                                                      displays: [builtIn, external]))
        XCTAssertNil(PanelPlacement.restore(saved, displays: [builtIn]))   // caller falls back to the notch default
    }

    func testDisplayFoundByNameWhenItsIDChanged() throws {
        let saved = try XCTUnwrap(PanelPlacement.save(CGRect(x: 2000, y: 900, width: 520, height: 160),
                                                      displays: [builtIn, external]))
        let renumbered = DisplayInfo(id: "7", name: "LG UltraFine", frame: external.frame)
        XCTAssertEqual(PanelPlacement.restore(saved, displays: [builtIn, renumbered]),
                       CGRect(x: 2000, y: 900, width: 520, height: 160))
        // Two displays with that name and neither has the ID: ambiguous, so no frame.
        let twin = DisplayInfo(id: "8", name: "LG UltraFine", frame: CGRect(x: 4072, y: 0, width: 2560, height: 1440))
        XCTAssertNil(PanelPlacement.restore(saved, displays: [builtIn, renumbered, twin]))
    }

    func testSaveUsesTheDisplayHoldingMostOfThePanel() throws {
        // Straddles the two displays, mostly on the external one.
        let saved = try XCTUnwrap(PanelPlacement.save(CGRect(x: 1400, y: 500, width: 520, height: 160),
                                                      displays: [builtIn, external]))
        XCTAssertEqual(saved.displayID, "2")
        XCTAssertEqual(saved.x, -112)
        XCTAssertNil(PanelPlacement.save(CGRect(x: 9000, y: 9000, width: 10, height: 10), displays: [builtIn, external]))
    }

    func testRestoreKeepsTheTopGripReachable() throws {
        let tiny = DisplayInfo(id: "1", name: "Built-in Retina Display", frame: CGRect(x: 0, y: 0, width: 1000, height: 600))
        // Saved on a bigger display mode: now too big and partly off the right and top edges.
        let saved = SavedPanelFrame(displayID: "1", displayName: tiny.name, x: 900, y: 500, width: 1400, height: 800)
        let r = try XCTUnwrap(PanelPlacement.restore(saved, displays: [tiny]))
        XCTAssertEqual(r.width, 1000)                       // shrunk to the display
        XCTAssertEqual(r.height, 600)
        XCTAssertLessThanOrEqual(r.maxY, tiny.frame.maxY)   // top edge (the grip) not above the display
        XCTAssertGreaterThanOrEqual(r.maxY, tiny.frame.minY + PanelPlacement.minVisible)
        XCTAssertLessThanOrEqual(r.minX, tiny.frame.maxX - PanelPlacement.minVisible)
        XCTAssertGreaterThanOrEqual(r.maxX, tiny.frame.minX + PanelPlacement.minVisible)
    }

    func testSavedFrameIsCodable() throws {
        let saved = SavedPanelFrame(displayID: "2", displayName: "LG UltraFine", x: 1, y: 2, width: 3, height: 4)
        let data = try JSONEncoder().encode(saved)
        XCTAssertEqual(try JSONDecoder().decode(SavedPanelFrame.self, from: data), saved)
    }
}
