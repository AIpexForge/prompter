import Foundation
import PrompterCore

/// Mic level for the meters, smoothed by `LevelBallistics`. Deliberately not observable: writing a level, once per
/// audio buffer, must never invalidate the script view or the main window. Only `LevelBeam` reads it, on its own
/// display-rate timeline. Lock-protected so any thread may write and the meter can read it from its timeline.
/// (The follow engine's pause detection gets the raw dBFS separately, so smoothing never delays a pause.)
final class LevelMonitor: @unchecked Sendable {
    private let lock = NSLock()
    private var ballistics = LevelBallistics()

    func push(dbfs: Double, at time: Double) { lock.withLock { ballistics.push(dbfs: dbfs, at: time) } }

    /// Level and peak-hold, 0...1, at `time` (seconds since the reference date, like the pushed times).
    func reading(at time: Double) -> LevelBallistics.Reading { lock.withLock { ballistics.reading(at: time) } }
}
