/// Left-to-right, wrapping placement of the script's word views (pure, platform independent).
public enum FlowMath {
    public struct Placement: Equatable, Sendable {
        /// Top-left corner of each item, in the order given.
        public var x: [Double]
        public var y: [Double]
        /// Total height of all rows.
        public var height: Double
    }

    /// Places items of the given widths in rows no wider than `maxWidth`. An item wider than `maxWidth` gets a
    /// row of its own. Every row is `rowHeight` tall; rows are `lineSpacing` apart, items `spacing` apart.
    public static func place(widths: [Double], rowHeight: Double, maxWidth: Double,
                             spacing: Double, lineSpacing: Double) -> Placement {
        var xs: [Double] = [], ys: [Double] = []
        var x = 0.0, y = 0.0
        for w in widths {
            if x > 0, x + w > maxWidth { x = 0; y += rowHeight + lineSpacing }
            xs.append(x); ys.append(y)
            x += w + spacing
        }
        return Placement(x: xs, y: ys, height: widths.isEmpty ? 0 : y + rowHeight)
    }
}
