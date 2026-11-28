import Foundation
import XCTest
@testable import PrompterCore

final class LevelBallisticsTests: XCTestCase {
    /// Feeds a constant level as buffers of `step` seconds from `from` to `to` (exclusive).
    func feed(_ m: inout LevelBallistics, dbfs: Double, from: Double, to: Double, step: Double = 0.02) {
        var t = from
        while t < to - 1e-9 { m.push(dbfs: dbfs, at: t); t += step }
    }

    func testDBFSMapsToZeroToOne() {
        XCTAssertEqual(LevelBallistics.normalized(dbfs: -60), 0)
        XCTAssertEqual(LevelBallistics.normalized(dbfs: -30), 0.5, accuracy: 1e-9)
        XCTAssertEqual(LevelBallistics.normalized(dbfs: 0), 1)
        XCTAssertEqual(LevelBallistics.normalized(dbfs: -160), 0)
        XCTAssertEqual(LevelBallistics.normalized(dbfs: 6), 1)
        XCTAssertEqual(LevelBallistics.normalized(dbfs: .nan), 0)
    }

    func testRisesFastAndFallsSlowly() {
        var m = LevelBallistics()
        m.push(dbfs: 0, at: 0)                                     // full scale from silence
        XCTAssertEqual(m.reading(at: m.config.attack).level, 1 - exp(-1), accuracy: 0.01)
        XCTAssertGreaterThan(m.reading(at: 0.25).level, 0.95)
        feed(&m, dbfs: 0, from: 0.02, to: 1.0)
        m.push(dbfs: -160, at: 1.0)                                // silence
        XCTAssertGreaterThan(m.reading(at: 1.06).level, 0.8)       // a release is much slower than an attack
        XCTAssertEqual(m.reading(at: 1.0 + m.config.release).level, exp(-1), accuracy: 0.02)
    }

    func testUsesRealTimeNotBufferCount() {
        // The same 120 ms of sound gives the same level whether it came as 2 buffers or 12.
        var coarse = LevelBallistics(), fine = LevelBallistics()
        feed(&coarse, dbfs: -12, from: 0, to: 0.12, step: 0.06)
        feed(&fine, dbfs: -12, from: 0, to: 0.12, step: 0.01)
        XCTAssertEqual(coarse.reading(at: 0.12).level, fine.reading(at: 0.12).level, accuracy: 0.005)
    }

    func testSmoothsBufferToBufferJitter() {
        // Speech-like RMS jumping between -20 and -40 dBFS every 20 ms: the raw bar swings by a third of its width.
        var m = LevelBallistics()
        var t = 0.0, lo = 1.0, hi = 0.0
        for i in 0..<100 {
            m.push(dbfs: i % 2 == 0 ? -20 : -40, at: t)
            if t > 1 { let v = m.reading(at: t).level; lo = min(lo, v); hi = max(hi, v) }
            t += 0.02
        }
        XCTAssertLessThan(hi - lo, 0.1)
        XCTAssertGreaterThan(lo, 0.3)
    }

    func testPeakHoldsThenDecaysButNeverBelowTheLevel() {
        var m = LevelBallistics()
        feed(&m, dbfs: 0, from: 0, to: 0.3)
        let peak = m.reading(at: 0.3).peak
        XCTAssertGreaterThan(peak, 0.95)
        m.push(dbfs: -160, at: 0.3)
        XCTAssertEqual(m.reading(at: 0.3 + m.config.peakHold - 0.05).peak, peak, accuracy: 1e-9)   // held
        let later = m.reading(at: 0.3 + m.config.peakHold + 0.3)
        XCTAssertLessThan(later.peak, peak)                                                    // decaying
        XCTAssertGreaterThanOrEqual(later.peak, later.level)
    }

    func testFallsToZeroWhenBuffersStop() {
        var m = LevelBallistics()
        feed(&m, dbfs: -6, from: 0, to: 0.5)
        // Last buffer at 0.48 was loud, then the mic went away: the bar must not stay up.
        XCTAssertLessThan(m.reading(at: 3).level, 0.02)
        XCTAssertLessThan(m.reading(at: 5).peak, 0.02)
    }

    func testReadingBetweenBuffersMovesSmoothlyTowardTheLatestLevel() {
        var m = LevelBallistics()
        m.push(dbfs: 0, at: 0)
        var last = 0.0
        for k in 1...3 {   // 60 fps frames drawn before the next 50 ms buffer arrives
            let v = m.reading(at: Double(k) / 60).level
            XCTAssertGreaterThanOrEqual(v, last)
            last = v
        }
        XCTAssertLessThan(last, 1)
    }
}
