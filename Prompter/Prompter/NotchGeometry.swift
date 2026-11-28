import CoreGraphics

/// Pure frame maths for placing the prompter panel under the notch. Inputs mirror NSScreen properties.
struct ScreenMetrics: Equatable {
    var frame: CGRect                 // NSScreen.frame
    var safeAreaTop: CGFloat          // NSScreen.safeAreaInsets.top (0 when no notch)
    var auxiliaryTopLeft: CGRect?     // NSScreen.auxiliaryTopLeftArea
    var auxiliaryTopRight: CGRect?    // NSScreen.auxiliaryTopRightArea
    var menuBarHeight: CGFloat = 24   // used when there is no notch
}

enum NotchGeometry {
    static let defaultSize = CGSize(width: 520, height: 160)

    /// Default panel frame (AppKit coordinates, origin bottom-left): centred on the notch, top edge just below it.
    static func defaultPanelFrame(on s: ScreenMetrics, size: CGSize = defaultSize) -> CGRect {
        let centerX: CGFloat
        if let l = s.auxiliaryTopLeft, let r = s.auxiliaryTopRight {
            centerX = (l.maxX + r.minX) / 2
        } else {
            centerX = s.frame.midX
        }
        let topInset = s.safeAreaTop > 0 ? s.safeAreaTop : s.menuBarHeight
        let top = s.frame.maxY - topInset
        var x = centerX - size.width / 2
        x = max(min(x, s.frame.maxX - size.width), s.frame.minX)  // left edge wins on screens narrower than the panel
        return CGRect(x: x, y: top - size.height, width: size.width, height: size.height)
    }
}
