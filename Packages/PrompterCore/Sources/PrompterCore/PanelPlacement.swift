#if canImport(CoreGraphics)
import CoreGraphics
#endif
import Foundation

/// One display, as the panel code sees it (mirrors NSScreen). Frames are in AppKit global coordinates
/// (origin bottom-left, y up) and include the menu bar and notch area.
public struct DisplayInfo: Equatable, Sendable {
    /// Stable display identifier (the CGDirectDisplayID, as text).
    public var id: String
    /// NSScreen.localizedName, used when the ID changed (e.g. the display came back on another port).
    public var name: String
    public var frame: CGRect

    public init(id: String, name: String, frame: CGRect) {
        self.id = id
        self.name = name
        self.frame = frame
    }
}

/// The prompter panel's last frame, relative to the display it was on, so it comes back on that display even if
/// the display arrangement changed.
public struct SavedPanelFrame: Codable, Equatable, Sendable {
    public var displayID: String
    public var displayName: String
    /// Origin relative to the display frame's origin.
    public var x: Double
    public var y: Double
    public var width: Double
    public var height: Double

    public init(displayID: String, displayName: String, x: Double, y: Double, width: Double, height: Double) {
        self.displayID = displayID
        self.displayName = displayName
        self.x = x
        self.y = y
        self.width = width
        self.height = height
    }
}

/// Saving and restoring the free-floating prompter panel's frame (pure; the app feeds it NSScreen data).
public enum PanelPlacement {
    /// Points of the panel that must stay on its display after a restore, so its top-edge grip can be reached.
    public static let minVisible = 40.0

    /// The frame relative to the display that holds most of it; nil when it is on no display at all.
    public static func save(_ frame: CGRect, displays: [DisplayInfo]) -> SavedPanelFrame? {
        func overlap(_ d: DisplayInfo) -> Double {
            let i = d.frame.intersection(frame)
            return i.isNull ? 0 : Double(i.width * i.height)
        }
        guard let best = displays.max(by: { overlap($0) < overlap($1) }), overlap(best) > 0 else { return nil }
        return SavedPanelFrame(displayID: best.id, displayName: best.name,
                               x: Double(frame.minX - best.frame.minX), y: Double(frame.minY - best.frame.minY),
                               width: Double(frame.width), height: Double(frame.height))
    }

    /// Where to put the panel at launch: on the display it was saved on (matched by ID, else by a unique name),
    /// at the same place relative to it. Nil when that display is gone: the caller falls back to the notch default.
    /// The frame is kept as saved (over the menu bar and notch is fine) except that it is shrunk to fit the display
    /// and pulled in just enough that its top edge is on the display and `minVisible` points of it can be grabbed.
    public static func restore(_ saved: SavedPanelFrame, displays: [DisplayInfo]) -> CGRect? {
        let byName = displays.filter { $0.name == saved.displayName }
        guard let d = displays.first(where: { $0.id == saved.displayID }) ?? (byName.count == 1 ? byName[0] : nil)
        else { return nil }
        let f = d.frame
        let w = min(saved.width, Double(f.width)), h = min(saved.height, Double(f.height))
        var x = Double(f.minX) + saved.x, y = Double(f.minY) + saved.y
        x = min(max(x, Double(f.minX) + minVisible - w), Double(f.maxX) - minVisible)
        let top = min(max(y + h, Double(f.minY) + minVisible), Double(f.maxY))
        y = top - h
        return CGRect(x: x, y: y, width: w, height: h)
    }
}
