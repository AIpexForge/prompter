import Carbon.HIToolbox
import Foundation

/// Global hotkeys via Carbon RegisterEventHotKey (no Accessibility permission needed).
/// Defaults: ctrl+opt+cmd+R = record toggle, ctrl+opt+cmd+P = pause toggle.
@MainActor
final class HotKeys {
    nonisolated(unsafe) private static var handlers: [UInt32: @MainActor () -> Void] = [:]
    private var refs: [EventHotKeyRef?] = []
    private var installed = false

    /// Returns false when macOS refused the shortcut (e.g. another app already registered it).
    @discardableResult
    func register(id: UInt32, keyCode: Int, handler: @escaping @MainActor () -> Void) -> Bool {
        installHandlerIfNeeded()
        Self.handlers[id] = handler
        var ref: EventHotKeyRef?
        let hotKeyID = EventHotKeyID(signature: OSType(0x5052_4D54), id: id) // 'PRMT'
        let mods = UInt32(controlKey | optionKey | cmdKey)
        let status = RegisterEventHotKey(UInt32(keyCode), mods, hotKeyID, GetApplicationEventTarget(), 0, &ref)
        refs.append(ref)
        return status == noErr
    }

    /// Registers ⌃⌥⌘R and ⌃⌥⌘P; returns the ones that could not be registered.
    func registerDefaults(record: @escaping @MainActor () -> Void, pause: @escaping @MainActor () -> Void) -> [String] {
        var taken: [String] = []
        if !register(id: 1, keyCode: kVK_ANSI_R, handler: record) { taken.append("⌃⌥⌘R") }
        if !register(id: 2, keyCode: kVK_ANSI_P, handler: pause) { taken.append("⌃⌥⌘P") }
        return taken
    }

    private func installHandlerIfNeeded() {
        guard !installed else { return }
        installed = true
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, event, _ in
            var hk = EventHotKeyID()
            GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                              nil, MemoryLayout<EventHotKeyID>.size, nil, &hk)
            let id = hk.id
            DispatchQueue.main.async { MainActor.assumeIsolated { HotKeys.handlers[id]?() } }
            return noErr
        }, 1, &spec, nil, nil)
    }
}
