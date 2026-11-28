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
        s.fontSize = 48; s.followMode = .timed; s.cameraID = "cam-1"
        let s2 = AppSettings(defaults: d)
        XCTAssertEqual(s2.fontSize, 48)
        XCTAssertEqual(s2.followMode, .timed)
        XCTAssertEqual(s2.cameraID, "cam-1")
    }
}
