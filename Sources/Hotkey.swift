import ApplicationServices
import CoreGraphics
import Foundation

/// Watches for Option (⌥) held down on its own, and released. Needs Accessibility permission.
final class HotkeyMonitor {
    private var tap: CFMachPort?
    private var source: CFRunLoopSource?
    private var altDown = false

    var onOptionDown: (() -> Void)?
    var onOptionUp: (() -> Void)?
    /// Option held and another key or modifier pressed: cancel the dictation.
    var onCancel: (() -> Void)?
    var onTerminalEvent: ((CGEvent?) -> Void)?
    /// Cancel edit tracking on shortcuts such as paste and undo.
    var onDiscardCorrection: (() -> Void)?
    /// Any user typing or click outside a dictation (ends paste continuation).
    var onUserInput: (() -> Void)?

    /// Marks our own synthetic ⌘V so it is not mistaken for user input.
    static let syntheticMarker: Int64 = 0x0056_4F49_4345

    func start() -> Bool {
        #if FULL
        let mask = (1 << CGEventType.flagsChanged.rawValue) | (1 << CGEventType.keyDown.rawValue)
            | (1 << CGEventType.leftMouseDown.rawValue) | (1 << CGEventType.rightMouseDown.rawValue)
            | (1 << CGEventType.otherMouseDown.rawValue)
        let callback: CGEventTapCallBack = { _, type, event, refcon in
            if let refcon = refcon {
                let mon = Unmanaged<HotkeyMonitor>.fromOpaque(refcon).takeUnretainedValue()
                mon.handle(type: type, event: event)
            }
            return Unmanaged.passUnretained(event)
        }
        guard let tap = CGEvent.tapCreate(tap: .cgSessionEventTap,
                                          place: .headInsertEventTap,
                                          options: .listenOnly,
                                          eventsOfInterest: CGEventMask(mask),
                                          callback: callback,
                                          userInfo: Unmanaged.passUnretained(self).toOpaque())
        else { return false }
        self.tap = tap
        let src = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        source = src
        CFRunLoopAddSource(CFRunLoopGetMain(), src, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
        return true
        #else
        return false
        #endif
    }

    func stop() {
        #if FULL
        if let tap = tap { CGEvent.tapEnable(tap: tap, enable: false) }
        #endif
        if let src = source { CFRunLoopRemoveSource(CFRunLoopGetMain(), src, .commonModes) }
        tap = nil
        source = nil
    }

    private func handle(type: CGEventType, event: CGEvent) {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            onDiscardCorrection?()
            #if FULL
            if let t = tap { CGEvent.tapEnable(tap: t, enable: true) }
            #endif
            return
        }
        if type == .flagsChanged {
            let flags = event.flags
            let alt = flags.contains(.maskAlternate)
            let others = flags.intersection([.maskShift, .maskControl, .maskCommand])
            if alt && !altDown && others.isEmpty {
                altDown = true
                DispatchQueue.main.async { [weak self] in self?.onOptionDown?() }
            } else if altDown && !others.isEmpty {
                altDown = false
                DispatchQueue.main.async { [weak self] in self?.onCancel?() }
            } else if !alt && altDown {
                altDown = false
                DispatchQueue.main.async { [weak self] in self?.onOptionUp?() }
            }
        } else if type == .leftMouseDown || type == .rightMouseDown || type == .otherMouseDown {
            onTerminalEvent?(nil)
            DispatchQueue.main.async { [weak self] in self?.onUserInput?() }
        } else if type == .keyDown {
            if event.getIntegerValueField(.eventSourceUserData) == Self.syntheticMarker { return }
            onTerminalEvent?(event)
            if event.flags.contains(.maskCommand) {
                DispatchQueue.main.async { [weak self] in self?.onDiscardCorrection?() }
            }
            if altDown {
                altDown = false
                DispatchQueue.main.async { [weak self] in self?.onCancel?() }
            } else {
                DispatchQueue.main.async { [weak self] in self?.onUserInput?() }
            }
        }
    }
}
