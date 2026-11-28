/// Where the prompter scrolls to: the wrapped row that holds the current word is pinned to the top of the script
/// area, so the top line is always the line to read.
///
/// The view uses `pinnedWord`, `topInset`, `viewportHeight`, `bottomPadding` and `scrollDuration`, and scrolls with
/// `scrollTo(word, anchor: .top)`. `rowStart`, `offset(pinning:)` and `maxOffset` state, in terms of `FlowMath`
/// positions, what that scroll must come to (a word's top is its row's top; the last row can reach the top); the
/// tests hold the layout maths to it. They do not exercise SwiftUI's scrolling: only the Mac can.
public enum ReadingLine {
    /// Height of the strip at the top of the panel that holds the drag grip. The script area starts below it, so
    /// the pinned row is never clipped by the panel's edge or hidden under the grip.
    public static let topInset = 18.0

    /// Seconds a row change takes (ease-out). A newer scroll retargets one that is still running.
    public static let scrollDuration = 0.18

    /// Height of the script area in a panel `panelHeight` tall.
    public static func viewportHeight(panelHeight: Double) -> Double { max(0, panelHeight - topInset) }

    /// The word whose row is pinned to the top: the current word (the first word too); the last word once the script
    /// is finished, so the last line stays in place; nil for an empty script.
    public static func pinnedWord(current: Int?, wordCount: Int) -> Int? {
        guard wordCount > 0 else { return nil }
        return min(max(current ?? wordCount - 1, 0), wordCount - 1)
    }

    /// The first word of the wrapped row that holds `word`. `y` is every word's top, as `FlowMath.place` gives it:
    /// the words of one row share their top.
    public static func rowStart(of word: Int, y: [Double]) -> Int {
        guard !y.isEmpty else { return 0 }
        var start = min(max(word, 0), y.count - 1)
        while start > 0, y[start - 1] == y[start] { start -= 1 }
        return start
    }

    /// The scroll offset that puts the row of `word` at the top of the script area: that row's top. Every word of
    /// a row gives the same offset, so the script only moves when the row changes.
    public static func offset(pinning word: Int, y: [Double]) -> Double {
        guard !y.isEmpty else { return 0 }
        return y[min(max(word, 0), y.count - 1)]
    }

    /// Empty space to add below the script so its last row can be pinned at the top too.
    public static func bottomPadding(viewportHeight: Double, rowHeight: Double) -> Double {
        max(0, viewportHeight - rowHeight)
    }

    /// The furthest a scroll view can scroll.
    public static func maxOffset(contentHeight: Double, viewportHeight: Double) -> Double {
        max(0, contentHeight - viewportHeight)
    }
}
