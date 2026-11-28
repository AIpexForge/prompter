import XCTest
@testable import PrompterCore

/// Mains-powered lights flicker at twice the mains frequency. A rolling-shutter camera turns that into bands; the
/// bands roll through the picture unless the frame rate divides the flicker frequency.
final class AntiFlickerTests: XCTestCase {
    typealias Range = AntiFlicker.FrameRateRange
    typealias Format = AntiFlicker.Format

    // MARK: Mains frequency

    func testSettingGivesTheMainsFrequency() {
        XCTAssertEqual(AntiFlicker.mainsHz(.hz60, regionCode: "DE"), 60)
        XCTAssertEqual(AntiFlicker.mainsHz(.hz50, regionCode: "US"), 50)
    }

    func testAutoUsesTheRegion() {
        XCTAssertEqual(AntiFlicker.mainsHz(.auto, regionCode: "US"), 60)
        XCTAssertEqual(AntiFlicker.mainsHz(.auto, regionCode: "CA"), 60)
        XCTAssertEqual(AntiFlicker.mainsHz(.auto, regionCode: "GB"), 50)
        XCTAssertEqual(AntiFlicker.mainsHz(.auto, regionCode: "de"), 50)
        XCTAssertEqual(AntiFlicker.mainsHz(.auto, regionCode: nil), 60)   // unknown: the default
    }

    func testTheDefaultSettingIs60Hz() {
        XCTAssertEqual(AntiFlickerSetting.standard, .hz60)
        XCTAssertEqual(AntiFlickerSetting(rawValue: "hz60"), .hz60)   // the stored form
    }

    // MARK: Which frame rates roll

    func testGeorgesTakeRolledAtFiveHertz() {
        // 25 fps under 60 Hz lights: 120 / 25 = 4.8 flicker cycles per frame, so the bands slip 0.2 cycle per frame.
        XCTAssertEqual(AntiFlicker.beatHz(fps: 25, mainsHz: 60), 5, accuracy: 1e-9)
        XCTAssertFalse(AntiFlicker.isSteady(fps: 25, mainsHz: 60))
    }

    func testThirtyAndSixtyStandStillUnder60Hz() {
        XCTAssertEqual(AntiFlicker.beatHz(fps: 30, mainsHz: 60), 0, accuracy: 1e-9)
        XCTAssertEqual(AntiFlicker.beatHz(fps: 60, mainsHz: 60), 0, accuracy: 1e-9)
        XCTAssertTrue(AntiFlicker.isSteady(fps: 30, mainsHz: 60))
        XCTAssertTrue(AntiFlicker.isSteady(fps: 29.97, mainsHz: 60))   // crawls once every 8 s: fine
        XCTAssertFalse(AntiFlicker.isSteady(fps: 0, mainsHz: 60))
    }

    func testTwentyFiveAndFiftyStandStillUnder50Hz() {
        XCTAssertTrue(AntiFlicker.isSteady(fps: 25, mainsHz: 50))
        XCTAssertTrue(AntiFlicker.isSteady(fps: 50, mainsHz: 50))
        XCTAssertEqual(AntiFlicker.beatHz(fps: 30, mainsHz: 50), 10, accuracy: 1e-9)
    }

    func testPreferredFrameRates() {
        XCTAssertEqual(Array(AntiFlicker.steadyFrameRates(mainsHz: 60).prefix(2)), [30, 60])
        XCTAssertEqual(Array(AntiFlicker.steadyFrameRates(mainsHz: 50).prefix(2)), [25, 50])
        XCTAssertFalse(AntiFlicker.steadyFrameRates(mainsHz: 60).contains(25))
        for fps in AntiFlicker.steadyFrameRates(mainsHz: 60) { XCTAssertTrue(AntiFlicker.isSteady(fps: fps, mainsHz: 60)) }
    }

    // MARK: Choosing the camera format

    func testTheLargestFormatThatDoesThirtyWins() {
        // 4K at 30 beats 1080p at 60: resolution first, as before; 4K60 is not needed.
        let formats = [Format(width: 1280, height: 720, ranges: [Range(min: 1, max: 60)]),
                       Format(width: 3840, height: 2160, ranges: [Range(min: 1, max: 30)]),
                       Format(width: 1920, height: 1080, ranges: [Range(min: 1, max: 60)])]
        let c = AntiFlicker.chooseFormat(formats, mainsHz: 60)
        XCTAssertEqual(c?.formatIndex, 1)
        XCTAssertEqual(c?.fps, 30)
        XCTAssertEqual(c?.isSteady, true)
        XCTAssertEqual(c?.duration, .rangeMax)   // 30 is the top of 1...30: use the range's own shortest duration
    }

    func testNeverTwentyFiveUnder60HzWhenThirtyIsOffered() {
        // A camera that lists 25 and 30 as separate fixed rates (the usual shape on macOS).
        let formats = [Format(width: 1920, height: 1080, ranges: [Range(min: 25, max: 25), Range(min: 30, max: 30)])]
        let c = AntiFlicker.chooseFormat(formats, mainsHz: 60)
        XCTAssertEqual(c?.fps, 30)
        XCTAssertEqual(c?.rangeIndex, 1)
        XCTAssertEqual(c?.duration, .rangeMax)
    }

    func testFiftyHertzPicksTwentyFive() {
        let formats = [Format(width: 1920, height: 1080, ranges: [Range(min: 1, max: 30)])]
        let c = AntiFlicker.chooseFormat(formats, mainsHz: 50)
        XCTAssertEqual(c?.fps, 25)
        XCTAssertEqual(c?.duration, .exact)   // inside the range: ask for 1/25 s
        XCTAssertEqual(c?.isSteady, true)
    }

    func testAFixedNTSCRateCountsAsThirty() {
        let formats = [Format(width: 1920, height: 1080, ranges: [Range(min: 29.97, max: 29.97)])]
        let c = AntiFlicker.chooseFormat(formats, mainsHz: 60)
        XCTAssertEqual(c?.fps ?? 0, 29.97, accuracy: 0.001)   // what the camera will really deliver
        XCTAssertEqual(c?.duration, .rangeMax)
        XCTAssertEqual(c?.isSteady, true)
    }

    func testSixtyWhenThirtyIsNotOffered() {
        let formats = [Format(width: 1920, height: 1080, ranges: [Range(min: 60, max: 60)]),
                       Format(width: 1280, height: 720, ranges: [Range(min: 50, max: 50)])]
        let c = AntiFlicker.chooseFormat(formats, mainsHz: 60)
        XCTAssertEqual(c?.formatIndex, 0)
        XCTAssertEqual(c?.fps, 60)
    }

    func testACameraThatOnlyDoesTwentyFiveIsUsedAndFlagged() {
        let formats = [Format(width: 1920, height: 1080, ranges: [Range(min: 25, max: 25)])]
        let c = AntiFlicker.chooseFormat(formats, mainsHz: 60)
        XCTAssertEqual(c?.fps, 25)
        XCTAssertEqual(c?.isSteady, false)   // nothing better: record anyway, and say so
        XCTAssertNil(AntiFlicker.chooseFormat([], mainsHz: 60))
        XCTAssertNil(AntiFlicker.chooseFormat([Format(width: 1920, height: 1080, ranges: [])], mainsHz: 60))
    }

    func testEqualSizesKeepTheFirstFormat() {
        let formats = [Format(width: 1920, height: 1080, ranges: [Range(min: 1, max: 30)]),
                       Format(width: 1920, height: 1080, ranges: [Range(min: 1, max: 60)])]
        XCTAssertEqual(AntiFlicker.chooseFormat(formats, mainsHz: 60)?.formatIndex, 0)
    }

    // MARK: Exposure (not settable through AVFoundation on macOS; kept for the caption and for iOS-style cameras)

    func testSteadyExposuresAreWholeFlickerCycles() {
        let e = AntiFlicker.steadyExposures(mainsHz: 60, minDuration: 1.0 / 8000, maxDuration: 1.0 / 30)
        XCTAssertEqual(e.count, 4)
        for (n, d) in e.enumerated() { XCTAssertEqual(d, Double(n + 1) / 120, accuracy: 1e-12) }   // 1/120 ... 1/30
        XCTAssertEqual(AntiFlicker.steadyExposures(mainsHz: 50, minDuration: 0, maxDuration: 1.0 / 25).last ?? 0, 1.0 / 25, accuracy: 1e-12)
    }

    func testBestExposureIsTheLongestSteadyOneNotOverTheWish() {
        XCTAssertEqual(AntiFlicker.bestExposure(wanted: 1.0 / 50, mainsHz: 60, minDuration: 1.0 / 8000, maxDuration: 1.0 / 30) ?? 0,
                       1.0 / 60, accuracy: 1e-12)
        // Brighter than 1/120 s allows: the shortest steady exposure, never a shorter one that would band.
        XCTAssertEqual(AntiFlicker.bestExposure(wanted: 1.0 / 500, mainsHz: 60, minDuration: 1.0 / 8000, maxDuration: 1.0 / 30) ?? 0,
                       1.0 / 120, accuracy: 1e-12)
        // A format that cannot expose for a whole cycle has no steady exposure.
        XCTAssertNil(AntiFlicker.bestExposure(wanted: 1.0 / 60, mainsHz: 60, minDuration: 1.0 / 8000, maxDuration: 1.0 / 240))
    }

    // MARK: What the app shows

    func testCaption() {
        XCTAssertEqual(AntiFlicker.caption(width: 1920, height: 1080, fps: 30, mainsHz: 60),
                       "1920×1080 · 30 fps · Anti-flicker 60 Hz: frame rate only")
        XCTAssertEqual(AntiFlicker.caption(width: 1920, height: 1080, fps: 29.97, mainsHz: 60),
                       "1920×1080 · 29.97 fps · Anti-flicker 60 Hz: frame rate only")
        XCTAssertEqual(AntiFlicker.caption(width: 1920, height: 1080, fps: 25, mainsHz: 60),
                       "1920×1080 · 25 fps · Anti-flicker 60 Hz: not possible at 25 fps")
    }

    func testTakeWarningOnlyWhenTheRecordedRateRolls() {
        XCTAssertNil(AntiFlicker.takeWarning(recordedFps: 30, mainsHz: 60))
        XCTAssertNil(AntiFlicker.takeWarning(recordedFps: 29.97, mainsHz: 60))
        XCTAssertNil(AntiFlicker.takeWarning(recordedFps: 0, mainsHz: 60))   // could not be read: say nothing
        XCTAssertEqual(AntiFlicker.takeWarning(recordedFps: 25, mainsHz: 60),
                       "recorded at 25 fps: under 60 Hz lights a band rolls through the picture")
    }

    func testVerticalCopyKeepsTheTakesFrameRate() {
        XCTAssertEqual(AntiFlicker.exportFrameRate(sourceFps: 30), 30)
        XCTAssertEqual(AntiFlicker.exportFrameRate(sourceFps: 29.97), 30)
        XCTAssertEqual(AntiFlicker.exportFrameRate(sourceFps: 25), 25)
        XCTAssertEqual(AntiFlicker.exportFrameRate(sourceFps: 59.94), 60)
        XCTAssertEqual(AntiFlicker.exportFrameRate(sourceFps: 0), 30)     // unknown
        XCTAssertEqual(AntiFlicker.exportFrameRate(sourceFps: 1000), 30)  // nonsense
    }

    // MARK: Review findings (2026-11-28)

    func testAFewDroppedFramesAreNotARollingBand() {
        // A file's frame rate is frames / duration: two dropped frames in a 15 s take read as 29.87 fps.
        XCTAssertNil(AntiFlicker.takeWarning(recordedFps: 29.87, mainsHz: 60))
        XCTAssertNil(AntiFlicker.takeWarning(recordedFps: 29.5, mainsHz: 60))
        XCTAssertEqual(AntiFlicker.takeWarning(recordedFps: 25.1, mainsHz: 60),
                       "recorded at 25 fps: under 60 Hz lights a band rolls through the picture")
        XCTAssertEqual(AntiFlicker.commonRate(29.87), 30)
        XCTAssertEqual(AntiFlicker.commonRate(24.8), 25)
        XCTAssertEqual(AntiFlicker.commonRate(23.976), 24)
        XCTAssertEqual(AntiFlicker.commonRate(59.6), 60)
        XCTAssertEqual(AntiFlicker.commonRate(27), 27)   // not near a usual rate: left alone
    }

    func testVerticalCopyOfATakeWithDroppedFramesStaysAtThirty() {
        XCTAssertEqual(AntiFlicker.exportFrameRate(sourceFps: 29.4), 30)   // was 29: a stutter
        XCTAssertEqual(AntiFlicker.exportFrameRate(sourceFps: 24.7), 25)
        XCTAssertEqual(AntiFlicker.exportFrameRate(sourceFps: 27), 27)
    }

    func testTwentyFourBeatsTwentyFiveUnder60Hz() {
        // 120 / 24 = 5: steady. A camera with only 24 and 25 must not be put on 25.
        let formats = [Format(width: 1920, height: 1080, ranges: [Range(min: 24, max: 24), Range(min: 25, max: 25)])]
        let c = AntiFlicker.chooseFormat(formats, mainsHz: 60)
        XCTAssertEqual(c?.fps, 24)
        XCTAssertEqual(c?.isSteady, true)
        // And 24 is better to watch than 15 when both are steady.
        let slow = [Format(width: 1920, height: 1080, ranges: [Range(min: 15, max: 15), Range(min: 24, max: 24)])]
        XCTAssertEqual(AntiFlicker.chooseFormat(slow, mainsHz: 60)?.fps, 24)
    }

    func testAChoiceIsOnlyCalledSteadyWhenItsRealRateIs() {
        // A fixed 30.14 is close enough to be offered as "30", but it rolls (0.56 Hz): choice and caption must agree.
        let formats = [Format(width: 1920, height: 1080, ranges: [Range(min: 30.14, max: 30.14)])]
        let c = AntiFlicker.chooseFormat(formats, mainsHz: 60)
        XCTAssertEqual(c?.fps ?? 0, 30.14, accuracy: 0.001)
        XCTAssertEqual(c?.isSteady, false)
        XCTAssertEqual(c.map { AntiFlicker.isSteady(fps: $0.fps, mainsHz: 60) }, false)
    }
}
