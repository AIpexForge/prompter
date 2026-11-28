import SwiftUI

/// Thin bar whose width follows the smoothed mic level (-60...0 dBFS), with a small peak-hold tick. It redraws
/// itself on its own timeline (up to 30 fps) from `LevelMonitor`, so mic buffers never re-render the views around it.
struct LevelBeam: View {
    let monitor: LevelMonitor

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30)) { context in
            let r = monitor.reading(at: context.date.timeIntervalSinceReferenceDate)
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Rectangle().fill(.green.opacity(0.8)).frame(width: g.size.width * r.level)
                    if r.peak > 0.01 {
                        Rectangle().fill(.green).frame(width: 2)
                            .offset(x: max(0, g.size.width * r.peak - 2))
                    }
                }
                .frame(width: g.size.width, height: g.size.height, alignment: .leading)
            }
        }
    }
}
