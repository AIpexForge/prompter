import AppKit
import SwiftUI
import UniformTypeIdentifiers

@main
struct PrompterApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate

    var body: some Scene {
        Window("Prompter", id: "main") {
            MainView().environment(delegate.app)
                .task { await delegate.app.start() }
        }
        .defaultSize(width: 900, height: 620)
        .commands {
            CommandGroup(after: .newItem) {
                Button("Import Script…") { delegate.importScript() }.keyboardShortcut("o")
            }
            CommandMenu("Recording") {
                Button("Start/Stop Recording") { delegate.app.toggleRecording() }.keyboardShortcut("r")
                Button("Pause/Resume Following (Space)") { delegate.app.toggleManualPause() }
                Button("Script Back One Line (↑)") { delegate.app.nudge(words: -8) }
                Button("Script Forward One Line (↓)") { delegate.app.nudge(words: 8) }
                Button("Restart Script") { delegate.app.resetScriptPosition() }.keyboardShortcut("0")
                Divider()
                Button("Snap Prompter to Notch") { delegate.panel?.resetToNotch() }
                Button("Show Prompter") { delegate.panel?.orderFrontRegardless() }
            }
        }
        Settings { SettingsView().environment(delegate.app) }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let app = AppState()
    private(set) var panel: PrompterPanel?
    private let hotKeys = HotKeys()
    private var keyMonitor: Any?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let panel = PrompterPanel(rootView: PrompterView().environment(app))
        panel.orderFrontRegardless()
        self.panel = panel
        // A few points of slack, so the edge of the panel is not read as "outside" while SwiftUI still says "inside".
        app.isPointerOverPanel = { [weak panel] in
            panel.map { $0.frame.insetBy(dx: -4, dy: -4).contains(NSEvent.mouseLocation) } ?? false
        }
        let taken = hotKeys.registerDefaults(record: { [app] in app.toggleRecording() },
                                             pause: { [app] in app.toggleManualPause() })
        if !taken.isEmpty {
            app.report("The global shortcut \(taken.joined(separator: " and ")) is in use by another app, so it won't work.")
        }
        installKeyMonitor()
    }

    /// Permission changes made in System Settings show up when the user comes back.
    func applicationDidBecomeActive(_ notification: Notification) { app.permissions.refresh() }

    /// Space / ↑ / ↓ (no modifiers) control the prompter from any Prompter window, except while typing in a text
    /// field or the script editor, so those keys still type normally there.
    private func installKeyMonitor() {
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [app] event in
            let plain = event.modifierFlags.intersection([.command, .option, .control, .shift]).isEmpty
            let code = event.keyCode
            guard plain, code == 49 || code == 125 || code == 126 else { return event }
            let handled = MainActor.assumeIsolated { () -> Bool in
                if NSApp.modalWindow != nil || NSApp.keyWindow is NSSavePanel { return false }   // Open/Save dialogs keep their keys
                if NSApp.keyWindow?.sheetParent != nil { return false }   // a sheet (the take player) keeps Space/arrows
                if NSApp.keyWindow?.firstResponder is NSText { return false }   // typing: let the key through
                switch code {
                case 49: app.toggleManualPause()        // Space
                case 126: app.nudge(words: -8)          // ↑
                default: app.nudge(words: 8)            // ↓
                }
                return true
            }
            return handled ? nil : event
        }
    }

    func importScript() {
        let open = NSOpenPanel()
        open.allowedContentTypes = [.plainText, UTType(filenameExtension: "md") ?? .plainText]
        guard open.runModal() == .OK, let url = open.url else { return }
        app.importScript(from: url)
    }
}
