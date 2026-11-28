import XCTest
@testable import Prompter

final class DeviceDefaultsTests: XCTestCase {
    let cams = [DeviceInfo(id: "b", name: "FaceTime HD", kind: .builtIn),
                DeviceInfo(id: "c", name: "George's iPhone", kind: .continuity)]
    // Order matters: the iPhone's mic is listed before the DJI receiver, as it can be when both are present.
    let mics = [DeviceInfo(id: "m", name: "MacBook Pro Microphone", kind: .builtIn),
                DeviceInfo(id: "i", name: "George's iPhone Microphone", kind: .other),
                DeviceInfo(id: "d", name: "DJI Mic 3", kind: .external)]
    func testSavedWins() { XCTAssertEqual(DeviceDefaults.pickCamera(saved: "b", available: cams)?.id, "b") }
    func testPrefersContinuity() { XCTAssertEqual(DeviceDefaults.pickCamera(saved: "gone", available: cams)?.id, "c") }
    func testPrefersUSBMicOverIPhoneMic() { XCTAssertEqual(DeviceDefaults.pickMic(saved: nil, available: mics)?.id, "d") }
    func testSavedMicWins() { XCTAssertEqual(DeviceDefaults.pickMic(saved: "i", available: mics)?.id, "i") }
    func testBuiltInMicBeatsIPhoneMicWhenNoUSB() {
        XCTAssertEqual(DeviceDefaults.pickMic(saved: nil, available: Array(mics.prefix(2)))?.id, "m")
    }
    func testEmpty() { XCTAssertNil(DeviceDefaults.pickMic(saved: nil, available: [])) }
    func testMicKindFromTransportType() {
        XCTAssertEqual(DeviceDefaults.micKind(transportType: 0x626C_746E), .builtIn)   // 'bltn'
        XCTAssertEqual(DeviceDefaults.micKind(transportType: 0x7573_6220), .external)  // 'usb '
        XCTAssertEqual(DeviceDefaults.micKind(transportType: 0x626C_7565), .other)     // 'blue' (Bluetooth)
        XCTAssertEqual(DeviceDefaults.micKind(transportType: 0), .other)
    }
}
