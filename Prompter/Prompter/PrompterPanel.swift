import AppKit
import SwiftUI

/// Borderless, non-activating floating panel that stays above apps, Spaces and full-screen windows.
final class PrompterPanel: NSPanel {
    init<Content: View>(rootView: Content) {
        super.init(contentRect: CGRect(origin: .zero, size: NotchGeometry.defaultSize),
                   styleMask: [.borderless, .nonactivatingPanel, .resizable, .fullSizeContentView],
                   backing: .buffered, defer: false)
        level = .statusBar
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        isMovableByWindowBackground = true
        hidesOnDeactivate = false
        becomesKeyOnlyIfNeeded = true
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        minSize = CGSize(width: 240, height: 80)
        // Best effort only: macOS 15+ ScreenCaptureKit recorders ignore this (see spec §7.4).
        sharingType = .none
        let host = NSHostingView(rootView: rootView)
        host.wantsLayer = true
        host.layer?.cornerRadius = 18
        host.layer?.masksToBounds = true
        contentView = host
        if !setFrameUsingName("PrompterPanel") { resetToNotch() }
        setFrameAutosaveName("PrompterPanel")
    }

    override var canBecomeKey: Bool { true }

    func resetToNotch() {
        guard let screen = Self.builtInScreen() else { return }
        let metrics = ScreenMetrics(frame: screen.frame, safeAreaTop: screen.safeAreaInsets.top,
                                    auxiliaryTopLeft: screen.auxiliaryTopLeftArea,
                                    auxiliaryTopRight: screen.auxiliaryTopRightArea,
                                    menuBarHeight: NSStatusBar.system.thickness)
        setFrame(NotchGeometry.defaultPanelFrame(on: metrics), display: true)
    }

    static func builtInScreen() -> NSScreen? {
        NSScreen.screens.first { $0.localizedName.localizedCaseInsensitiveContains("built-in") } ?? NSScreen.main
    }
}
