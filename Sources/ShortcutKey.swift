import Carbon.HIToolbox
import Foundation

/// ⌃⌥D, registered with the system. macOS tells the app about this one combination only,
/// so no permission is needed and no other key is ever seen.
final class ShortcutKey {
    static let label = "⌃⌥D"
    private var key: EventHotKeyRef?
    private var handler: EventHandlerRef?
    private let onDown: () -> Void
    private let onUp: () -> Void

    init?(onDown: @escaping () -> Void, onUp: @escaping () -> Void) {
        self.onDown = onDown
        self.onUp = onUp
        var events = [EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed)),
                      EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyReleased))]
        let callback: EventHandlerUPP = { _, event, context in
            guard let event, let context else { return OSStatus(eventNotHandledErr) }
            let me = Unmanaged<ShortcutKey>.fromOpaque(context).takeUnretainedValue()
            if GetEventKind(event) == UInt32(kEventHotKeyPressed) { me.onDown() } else { me.onUp() }
            return noErr
        }
        guard InstallEventHandler(GetApplicationEventTarget(), callback, 2, &events,
                                  Unmanaged.passUnretained(self).toOpaque(), &handler) == noErr else { return nil }
        let id = EventHotKeyID(signature: 0x53455345, id: 1) // "SESE"
        guard RegisterEventHotKey(UInt32(kVK_ANSI_D), UInt32(controlKey | optionKey), id,
                                  GetApplicationEventTarget(), 0, &key) == noErr else {
            RemoveEventHandler(handler)
            return nil
        }
    }

    deinit {
        if let key { UnregisterEventHotKey(key) }
        if let handler { RemoveEventHandler(handler) }
    }
}
