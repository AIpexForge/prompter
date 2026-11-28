import Foundation

/// Latest mic level. Deliberately not observable: writing a level, once per audio buffer, must never invalidate the
/// script view or the main window. Only `LevelBeam` reads it, on its own display-rate timeline.
/// Lock-protected so any thread may write and the meter can read it from its timeline closure.
final class LevelMonitor: @unchecked Sendable {
    private let lock = NSLock()
    private var _dbfs = -160.0

    func push(dbfs: Double, at time: Double) { lock.withLock { _dbfs = dbfs } }

    var dbfs: Double { lock.withLock { _dbfs } }
}
