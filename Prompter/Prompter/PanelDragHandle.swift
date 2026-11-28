import AppKit
import SwiftUI

/// Strip along the top edge of the prompter that moves the panel anywhere, on any display, including over the menu
/// bar and the notch. The grip shows while the pointer is over the panel. Double-click snaps the panel to the notch.
struct PanelGrip: View {
    let visible: Bool

    var body: some View {
        ZStack {
            PanelDragHandle()
            Capsule().fill(.white.opacity(0.55)).frame(width: 40, height: 5)
                .opacity(visible ? 1 : 0)
                .allowsHitTesting(false)
        }
        .frame(maxWidth: .infinity)
        .frame(height: 18)
    }
}

/// An AppKit view, because the script's scroll view fills the panel and swallows background drags, and because it
/// must take the first click while the non-activating panel is not key.
struct PanelDragHandle: NSViewRepresentable {
    func makeNSView(context: Context) -> PanelDragView {
        let view = PanelDragView()
        view.toolTip = "Drag to move the prompter anywhere. Double-click to snap it under the notch."
        return view
    }

    func updateNSView(_ nsView: PanelDragView, context: Context) {}
}

final class PanelDragView: NSView {
    private var dragStart: (mouse: NSPoint, origin: NSPoint)?

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    /// This view moves the window itself (setFrameOrigin is not limited to one screen or kept below the menu bar).
    override var mouseDownCanMoveWindow: Bool { false }

    override func resetCursorRects() { addCursorRect(bounds, cursor: .openHand) }

    override func mouseDown(with event: NSEvent) {
        guard let window else { return }
        if event.clickCount == 2 {
            dragStart = nil
            (window as? PrompterPanel)?.resetToNotch()
            return
        }
        dragStart = (NSEvent.mouseLocation, window.frame.origin)
        NSCursor.closedHand.push()
    }

    override func mouseDragged(with event: NSEvent) {
        guard let window, let start = dragStart else { return }
        let now = NSEvent.mouseLocation   // global screen coordinates, across all displays
        window.setFrameOrigin(NSPoint(x: start.origin.x + now.x - start.mouse.x,
                                      y: start.origin.y + now.y - start.mouse.y))
    }

    override func mouseUp(with event: NSEvent) {
        if dragStart != nil { NSCursor.pop() }
        dragStart = nil
    }
}
