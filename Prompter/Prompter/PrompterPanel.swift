import AppKit
import PrompterCore
import SwiftUI

/// Borderless, non-activating floating panel that stays above apps, Spaces and full-screen windows.
/// It can be placed anywhere on any display (over the menu bar and notch too) and comes back where it was left.
final class PrompterPanel: NSPanel {
    private static let frameKey = "prompterPanelFrame"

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
        // Our own frame memory instead of setFrameAutosaveName: AppKit's restore pulls the frame onto a screen and
        // below the menu bar, and keys it to global coordinates that change when displays are rearranged.
        restoreFrame()
        for name in [NSWindow.didMoveNotification, NSWindow.didResizeNotification] {
            _ = NotificationCenter.default.addObserver(forName: name, object: self, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.saveFrame() }
            }
        }
        // constrainFrameRect no longer pulls the panel back: if its display goes away, put it under the notch.
        _ = NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification,
                                                   object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.rescueIfOffScreen() }
        }
    }

    override var canBecomeKey: Bool { true }

    /// Free placement: never pull the panel below the menu bar or back onto one display (AppKit's default when a
    /// window moves, resizes or changes screens). Restores are kept reachable by `PanelPlacement.restore`.
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }

    /// "Snap to Notch": the default frame, centred under the notch of the built-in display.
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

    // MARK: Frame memory

    /// The last frame, on the display it was on; the notch default when there is none or that display is gone.
    private func restoreFrame() {
        if let data = UserDefaults.standard.data(forKey: Self.frameKey),
           let saved = try? JSONDecoder().decode(SavedPanelFrame.self, from: data),
           let frame = PanelPlacement.restore(saved, displays: Self.displays()) {
            setFrame(frame, display: true)
        } else {
            resetToNotch()
        }
    }

    private func rescueIfOffScreen() {
        if PanelPlacement.save(frame, displays: Self.displays()) == nil { resetToNotch() }
    }

    private func saveFrame() {
        guard let saved = PanelPlacement.save(frame, displays: Self.displays()),
              let data = try? JSONEncoder().encode(saved) else { return }
        UserDefaults.standard.set(data, forKey: Self.frameKey)
    }

    private static func displays() -> [DisplayInfo] {
        NSScreen.screens.map { screen in
            let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber
            return DisplayInfo(id: number.map { "\($0.uint32Value)" } ?? screen.localizedName,
                               name: screen.localizedName, frame: screen.frame)
        }
    }
}
