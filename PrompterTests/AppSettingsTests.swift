import XCTest
import PrompterCore
@testable import Prompter

@MainActor
final class AppSettingsTests: XCTestCase {
    func testDefaultsAndRoundTrip() {
        let d = UserDefaults(suiteName: "prompter.tests.\(UUID().uuidString)")!
        let s = AppSettings(defaults: d)
        XCTAssertEqual(s.fontSize, 34)
        XCTAssertEqual(s.lookAheadCount, 4)
        XCTAssertEqual(s.followMode, .voice)
        XCTAssertTrue(s.saveFolderPath.hasSuffix("Movies/Prompter"))
        XCTAssertEqual(s.backgroundColorHex, "#000000")
        XCTAssertTrue(s.showPreviewAfterRecording)
        XCTAssertEqual(s.antiFlicker, .hz60)
        s.fontSize = 48; s.followMode = .timed; s.cameraID = "cam-1"; s.backgroundColorHex = "#112233"
        s.showPreviewAfterRecording = false
        s.antiFlicker = .hz50
        let s2 = AppSettings(defaults: d)
        XCTAssertEqual(s2.fontSize, 48)
        XCTAssertEqual(s2.followMode, .timed)
        XCTAssertEqual(s2.cameraID, "cam-1")
        XCTAssertEqual(s2.backgroundColorHex, "#112233")
        XCTAssertFalse(s2.showPreviewAfterRecording)
        XCTAssertEqual(s2.antiFlicker, .hz50)
    }
}
