import AppKit
import CoreGraphics

/// Pastes text at the cursor with the clipboard and a synthetic ⌘V, then restores the clipboard.
enum Paster {
    private static let vKey: CGKeyCode = 9 // kVK_ANSI_V

    #if FULL
    @discardableResult
    static func paste(_ text: String) -> Bool {
        guard !text.isEmpty else { return false }
        guard Permissions.granted else {
            Log.write("paste refused: no permission to post key events")
            return false
        }
        let pb = NSPasteboard.general
        let saved = pb.string(forType: .string)
        pb.clearContents()
        pb.setString(text, forType: .string)
        let countAfterSet = pb.changeCount

        let src = CGEventSource(stateID: .hidSystemState)
        let down = CGEvent(keyboardEventSource: src, virtualKey: vKey, keyDown: true)
        down?.flags = .maskCommand
        down?.setIntegerValueField(.eventSourceUserData, value: HotkeyMonitor.syntheticMarker)
        let up = CGEvent(keyboardEventSource: src, virtualKey: vKey, keyDown: false)
        up?.flags = .maskCommand
        up?.setIntegerValueField(.eventSourceUserData, value: HotkeyMonitor.syntheticMarker)
        down?.post(tap: .cghidEventTap)
        up?.post(tap: .cghidEventTap)

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
            // Only restore if nothing else wrote to the clipboard meanwhile.
            guard pb.changeCount == countAfterSet else { return }
            pb.clearContents()
            if let s = saved { pb.setString(s, forType: .string) }
        }
        return true
    }

    /// ⌘Z in the front app, to take back the paste that was just made.
    static func undo() {
        guard Permissions.granted else { return }
        let src = CGEventSource(stateID: .hidSystemState)
        for down in [true, false] {
            let event = CGEvent(keyboardEventSource: src, virtualKey: 6, keyDown: down) // kVK_ANSI_Z
            event?.flags = .maskCommand
            event?.setIntegerValueField(.eventSourceUserData, value: HotkeyMonitor.syntheticMarker)
            event?.post(tap: .cghidEventTap)
        }
    }
    #else
    static func paste(_ text: String) -> Bool { false }
    static func undo() {}
    #endif

    static func copy(_ text: String) {
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(text, forType: .string)
    }
}
