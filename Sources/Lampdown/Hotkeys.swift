import Carbon.HIToolbox
import Foundation

/// Global shortcuts through Carbon RegisterEventHotKey: no Accessibility permission needed.
@MainActor
final class Hotkeys {
    struct Binding { let keyCode: Int; let action: @MainActor () -> Void }

    /// Control-Option-Command plus a key.
    static let modifiers = UInt32(controlKey | optionKey | cmdKey)
    private static var actions: [UInt32: @MainActor () -> Void] = [:]
    private var refs: [EventHotKeyRef] = []
    private(set) var failed: [Int] = []

    init(_ bindings: [Binding]) {
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, event, _ in
            var id = EventHotKeyID()
            GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                              nil, MemoryLayout<EventHotKeyID>.size, nil, &id)
            MainActor.assumeIsolated { Hotkeys.actions[id.id]?() }
            if TestHooks.trace { NSLog("Lampdown hotkey fired id=%u", id.id) }
            return noErr
        }, 1, &spec, nil, nil)
        for (i, b) in bindings.enumerated() {
            let id = UInt32(i + 1)
            var ref: EventHotKeyRef?
            let status = RegisterEventHotKey(UInt32(b.keyCode), Self.modifiers,
                                             EventHotKeyID(signature: OSType(0x4C4D5044), id: id), // 'LMPD'
                                             GetApplicationEventTarget(), 0, &ref)
            if status == noErr, let ref { refs.append(ref); Self.actions[id] = b.action } else { failed.append(b.keyCode) }
            if status != noErr { NSLog("Lampdown: shortcut keyCode=0x%02X not registered, status=%d", b.keyCode, status) }
        }
    }
}
