import Foundation

/// Meter ballistics: turns per-buffer RMS levels into a steady 0...1 bar with a peak-hold marker.
/// Exponential smoothing on real timestamps, faster up (attack) than down (release), so the bar neither jitters
/// with every buffer nor depends on how often buffers arrive. Pure: the app pushes levels as they come and reads
/// the meter at display time. (Pause detection keeps using the raw level; this is only for the eye.)
public struct LevelBallistics: Sendable {
    public struct Config: Sendable, Equatable {
        /// dBFS shown as an empty bar; 0 dBFS is full.
        public var floorDBFS = -60.0
        /// Time constants in seconds.
        public var attack = 0.065
        public var release = 0.35
        /// The peak marker stays this long, then falls at `peakFallPerSecond` (bar widths per second).
        public var peakHold = 0.8
        public var peakFallPerSecond = 0.8
        /// With no buffer for this long the input counts as silent (the mic stopped or went away).
        public var staleAfter = 0.3
        public init() {}
    }

    public struct Reading: Equatable, Sendable {
        public var level: Double
        public var peak: Double
    }

    public let config: Config
    private var level = 0.0          // smoothed level at `time`
    private var target = 0.0         // the latest buffer's level
    private var time: Double?
    private var peak = 0.0
    private var peakTime = -Double.infinity

    public init(config: Config = Config()) { self.config = config }

    /// dBFS -> 0...1, linear in dB between `floor` and 0 dBFS (NaN -> 0).
    public static func normalized(dbfs: Double, floor: Double = -60) -> Double {
        guard !dbfs.isNaN else { return 0 }
        return min(1, max(0, (dbfs - floor) / -floor))
    }

    /// One audio buffer's RMS level at time `t` (seconds).
    public mutating func push(dbfs: Double, at t: Double) {
        let current = smoothed(at: t)
        let held = heldPeak(at: t)
        level = current
        time = max(t, time ?? t)
        target = Self.normalized(dbfs: dbfs, floor: config.floorDBFS)
        if current >= held { peak = current; peakTime = t }
    }

    /// The meter at display time `t`; does not change the state, so it can be read every frame.
    public func reading(at t: Double) -> Reading {
        let l = smoothed(at: t)
        return Reading(level: l, peak: max(heldPeak(at: t), l))
    }

    private func smoothed(at t: Double) -> Double {
        guard let time else { return 0 }
        let dt = max(0, t - time)
        guard dt > config.staleAfter else { return approach(level, target, dt) }
        return approach(approach(level, target, config.staleAfter), 0, dt - config.staleAfter)
    }

    private func approach(_ from: Double, _ to: Double, _ dt: Double) -> Double {
        let tau = to > from ? config.attack : config.release
        return to + (from - to) * exp(-dt / tau)
    }

    private func heldPeak(at t: Double) -> Double {
        let age = t - peakTime
        guard age > config.peakHold else { return peak }
        return max(0, peak - config.peakFallPerSecond * (age - config.peakHold))
    }
}
