import Foundation
import XCTest
@testable import PrompterCore

final class FileNamingTests: XCTestCase {
    func testBaseName() {
        let d = Date(timeIntervalSince1970: 1_795_900_992) // 2026-11-28 21:23:12 UTC
        XCTAssertEqual(FileNaming.takeBaseName(for: d, timeZone: TimeZone(identifier: "UTC")!), "2026-11-28 21.23.12")
    }
    func testUniqueURL() {
        let folder = URL(fileURLWithPath: "/tmp/takes")
        let taken: Set<String> = ["/tmp/takes/a.mov", "/tmp/takes/a (2).mov"]
        let u = FileNaming.uniqueURL(in: folder, base: "a", exists: { taken.contains($0.path) })
        XCTAssertEqual(u.lastPathComponent, "a (3).mov")
        let v = FileNaming.uniqueURL(in: folder, base: "a", suffix: "-vertical", exists: { _ in false })
        XCTAssertEqual(v.lastPathComponent, "a-vertical.mov")
    }
}

final class CropMathTests: XCTestCase {
    func testCentredCrop4K() {
        XCTAssertEqual(CropMath.verticalCrop(width: 3840, height: 2160),
                       CropRect(x: 1313, y: 0, width: 1214, height: 2160))
    }
    func testCentredCrop1080p() {
        XCTAssertEqual(CropMath.verticalCrop(width: 1920, height: 1080),
                       CropRect(x: 657, y: 0, width: 606, height: 1080))
    }
    func testOffsetClamped() {
        XCTAssertEqual(CropMath.verticalCrop(width: 1920, height: 1080, offset: -5).x, 0)
        XCTAssertEqual(CropMath.verticalCrop(width: 1920, height: 1080, offset: 1).x, 1314)
    }
    func testAlreadyPortraitSource() {
        XCTAssertEqual(CropMath.verticalCrop(width: 1080, height: 1920),
                       CropRect(x: 0, y: 0, width: 1080, height: 1920))
    }
    func testPlacementCoversTheWholeRenderFrame() {
        // 1080p source: the crop is 606 wide, a little narrower than 9:16, so scaling by height alone
        // (1920/1080) would leave a 3 px black column. Aspect-fill must cover 1080x1920 completely.
        for (w, h) in [(1920.0, 1080.0), (3840.0, 2160.0), (1920.0, 1440.0), (1280.0, 720.0), (1080.0, 1920.0)] {
            let crop = CropMath.verticalCrop(width: w, height: h)
            let p = CropMath.placement(of: crop)
            XCTAssertGreaterThanOrEqual(crop.width * p.scale, 1080 - 1e-9, "\(w)x\(h)")
            XCTAssertGreaterThanOrEqual(crop.height * p.scale, 1920 - 1e-9, "\(w)x\(h)")
            XCTAssertLessThanOrEqual(p.dx, 1e-9); XCTAssertLessThanOrEqual(p.dy, 1e-9)
            XCTAssertLessThan(crop.height * p.scale - 1920, 8, "trims at most a few pixels")
        }
    }
    func testPlacementOfExactNineBySixteen() {
        XCTAssertEqual(CropMath.placement(of: CropRect(x: 0, y: 0, width: 1080, height: 1920)),
                       CropPlacement(scale: 1, dx: 0, dy: 0))
    }
}

final class FlowMathTests: XCTestCase {
    func testWrapsWhenTheRowIsFull() {
        let p = FlowMath.place(widths: [40, 40, 40, 40], rowHeight: 20, maxWidth: 100, spacing: 10, lineSpacing: 5)
        XCTAssertEqual(p.x, [0, 50, 0, 50])
        XCTAssertEqual(p.y, [0, 0, 25, 25])
        XCTAssertEqual(p.height, 45)
    }
    func testItemThatExactlyFitsStaysOnTheRow() {
        let p = FlowMath.place(widths: [45, 45], rowHeight: 20, maxWidth: 100, spacing: 10, lineSpacing: 5)
        XCTAssertEqual(p.y, [0, 0])
    }
    func testOverwideItemGetsItsOwnRow() {
        let p = FlowMath.place(widths: [30, 300, 30], rowHeight: 20, maxWidth: 100, spacing: 10, lineSpacing: 0)
        XCTAssertEqual(p.x, [0, 0, 0])
        XCTAssertEqual(p.y, [0, 20, 40])
        XCTAssertEqual(FlowMath.place(widths: [300], rowHeight: 20, maxWidth: 100, spacing: 10, lineSpacing: 0).y, [0])
    }
    func testEmpty() {
        XCTAssertEqual(FlowMath.place(widths: [], rowHeight: 20, maxWidth: 100, spacing: 10, lineSpacing: 5).height, 0)
    }
}

final class PreviewGuideTests: XCTestCase {
    func testCentredGuideIsTheSameMirroredOrNot() {
        let g = CropMath.previewGuide(sourceWidth: 1920, sourceHeight: 1080, offset: 0, mirrored: true)
        XCTAssertEqual(g.x, 657.0 / 1920, accuracy: 1e-9)
        XCTAssertEqual(g.width, 606.0 / 1920, accuracy: 1e-9)
        let unmirrored = CropMath.previewGuide(sourceWidth: 1920, sourceHeight: 1080, offset: 0, mirrored: false)
        XCTAssertEqual(unmirrored.x, g.x, accuracy: 1e-9)
        XCTAssertEqual(unmirrored.width, g.width, accuracy: 1e-9)
    }
    func testOffsetMovesTheGuideAndAMirroredPreviewFlipsIt() {
        // offset +1 crops the right edge of the recording; the selfie-mirrored preview shows that on its left.
        let plain = CropMath.previewGuide(sourceWidth: 1920, sourceHeight: 1080, offset: 1, mirrored: false)
        XCTAssertEqual(plain.x + plain.width, 1, accuracy: 1e-9)
        let mirrored = CropMath.previewGuide(sourceWidth: 1920, sourceHeight: 1080, offset: 1, mirrored: true)
        XCTAssertEqual(mirrored.x, 0, accuracy: 1e-9)
        XCTAssertEqual(mirrored.width, plain.width, accuracy: 1e-9)
    }
}
