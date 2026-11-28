import XCTest
@testable import Prompter

final class NotchGeometryTests: XCTestCase {
    func testCentredUnderNotch() {
        // 14" MacBook Pro-like: 1512x982 pt, notch between x=662 and x=850, safe-area top 38
        let s = ScreenMetrics(frame: CGRect(x: 0, y: 0, width: 1512, height: 982), safeAreaTop: 38,
                              auxiliaryTopLeft: CGRect(x: 0, y: 944, width: 662, height: 38),
                              auxiliaryTopRight: CGRect(x: 850, y: 944, width: 662, height: 38))
        let f = NotchGeometry.defaultPanelFrame(on: s)
        XCTAssertEqual(f, CGRect(x: 496, y: 784, width: 520, height: 160))
    }
    func testNoNotchUsesMenuBar() {
        let s = ScreenMetrics(frame: CGRect(x: 0, y: 0, width: 1920, height: 1080), safeAreaTop: 0,
                              auxiliaryTopLeft: nil, auxiliaryTopRight: nil, menuBarHeight: 24)
        XCTAssertEqual(NotchGeometry.defaultPanelFrame(on: s), CGRect(x: 700, y: 896, width: 520, height: 160))
    }
    func testClampedToScreen() {
        let s = ScreenMetrics(frame: CGRect(x: 0, y: 0, width: 400, height: 800), safeAreaTop: 0,
                              auxiliaryTopLeft: nil, auxiliaryTopRight: nil)
        XCTAssertEqual(NotchGeometry.defaultPanelFrame(on: s).minX, 0)
    }
}
