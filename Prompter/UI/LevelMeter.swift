import SwiftUI

/// Thin bar whose width follows the mic level (-60...0 dBFS). It redraws itself (up to 30 fps) from `LevelMonitor`,
/// so mic buffers never re-render the views around it.
struct LevelBeam: View {
    let monitor: LevelMonitor

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30)) { _ in
            GeometryReader { g in
                Rectangle().fill(.green.opacity(0.8))
                    .frame(width: g.size.width * max(0, min(1, (monitor.dbfs + 60) / 60)))
            }
        }
    }
}
