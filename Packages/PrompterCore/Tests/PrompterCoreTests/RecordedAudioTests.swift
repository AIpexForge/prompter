import XCTest
@testable import PrompterCore

/// The take's sound: the speech recognizer listens to its own 16 kHz mono feed, the file gets full quality.
final class RecordedAudioTests: XCTestCase {
    func testTheFileIsAAC48kHz() {
        let mono = RecordedAudio.settings(inputChannels: 1)
        XCTAssertEqual(mono.sampleRate, 48_000)
        XCTAssertEqual(mono.channels, 1)
        XCTAssertEqual(mono.bitRate, 128_000)
    }

    func testAStereoMicStaysStereo() {
        let stereo = RecordedAudio.settings(inputChannels: 2)
        XCTAssertEqual(stereo.channels, 2)
        XCTAssertEqual(stereo.bitRate, 192_000)
        XCTAssertEqual(stereo.sampleRate, 48_000)
    }

    func testOddChannelCountsAreKeptToOneOrTwo() {
        XCTAssertEqual(RecordedAudio.settings(inputChannels: 0).channels, 1)
        XCTAssertEqual(RecordedAudio.settings(inputChannels: nil).channels, 1)
        XCTAssertEqual(RecordedAudio.settings(inputChannels: 6).channels, 2)
    }

    func testATakeThatSoundsLikeAPhoneCallIsFlagged() {
        // The take of 2026-11-28 was 16 kHz mono: the speech feed's format had ended up in the file.
        XCTAssertEqual(RecordedAudio.warning(recordedSampleRate: 16_000), "audio recorded at 16 kHz instead of 48 kHz")
        XCTAssertNil(RecordedAudio.warning(recordedSampleRate: 48_000))
        XCTAssertNil(RecordedAudio.warning(recordedSampleRate: 44_100))   // a 44.1 kHz file is fine
        XCTAssertNil(RecordedAudio.warning(recordedSampleRate: 0))        // no audio track or unreadable: say nothing
    }
}
