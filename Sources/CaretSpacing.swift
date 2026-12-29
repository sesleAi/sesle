import ApplicationServices
import Foundation

/// Reads the character before the focused app's caret through Accessibility.
/// Only works when the app holds Accessibility (AX) trust; otherwise callers
/// fall back to continuation-only spacing.
enum CaretSpacing {
    static var canRead: Bool { AXIsProcessTrusted() }

    /// Title of the focused window of `pid`, used as tinyasr context biasing.
    static func focusedWindowTitle(pid: pid_t) -> String? {
        guard pid > 0, pid != getpid() else { return nil }
        let app = AXUIElementCreateApplication(pid)
        var windowRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(app, kAXFocusedWindowAttribute as CFString, &windowRef) == .success,
              let windowRef = windowRef else { return nil }
        var titleRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(windowRef as! AXUIElement, kAXTitleAttribute as CFString, &titleRef) == .success,
              let title = titleRef as? String, !title.isEmpty else { return nil }
        return title
    }

    static func charBeforeCaret(pid: pid_t) -> Character? {
        guard pid > 0, pid != getpid() else { return nil }
        let app = AXUIElementCreateApplication(pid)
        var focusedRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(app, kAXFocusedUIElementAttribute as CFString, &focusedRef) == .success,
              let focusedRef = focusedRef else { return nil }
        let focused = focusedRef as! AXUIElement

        var rangeRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(focused, kAXSelectedTextRangeAttribute as CFString, &rangeRef) == .success,
              let rangeVal = rangeRef else { return nil }
        var range = CFRange()
        guard AXValueGetValue(rangeVal as! AXValue, .cfRange, &range),
              range.length == 0, range.location > 0 else { return nil }

        // One UTF-16 unit, or two when it is half of a surrogate pair.
        for units in 1...min(2, range.location) {
            var previous = CFRange(location: range.location - units, length: units)
            guard let parameter = AXValueCreate(.cfRange, &previous) else { continue }
            var textRef: CFTypeRef?
            guard AXUIElementCopyParameterizedAttributeValue(focused,
                                                             kAXStringForRangeParameterizedAttribute as CFString,
                                                             parameter, &textRef) == .success,
                  let text = textRef as? String, let ch = text.last else { continue }
            return ch
        }
        return nil
    }
}
