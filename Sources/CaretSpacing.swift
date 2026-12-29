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

    /// Up to `maxChars` of the text before the caret in `pid`'s focused field,
    /// used as tinyasr context biasing so the names in the document are spelled
    /// the way they are written there.
    static func textBeforeCaret(pid: pid_t, maxChars: Int = 500) -> String? {
        guard pid > 0, pid != getpid() else { return nil }
        let app = AXUIElementCreateApplication(pid)
        var focusedRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(app, kAXFocusedUIElementAttribute as CFString, &focusedRef) == .success,
              let focusedRef = focusedRef else { return nil }
        let focused = focusedRef as! AXUIElement

        var subrole: CFTypeRef?
        AXUIElementCopyAttributeValue(focused, kAXSubroleAttribute as CFString, &subrole)
        guard subrole as? String != kAXSecureTextFieldSubrole else { return nil }
        var rangeRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(focused, kAXSelectedTextRangeAttribute as CFString, &rangeRef) == .success,
              let rangeVal = rangeRef else { return nil }
        var selection = CFRange()
        guard AXValueGetValue(rangeVal as! AXValue, .cfRange, &selection),
              selection.location > 0 else { return nil }

        let length = min(maxChars, selection.location)
        var range = CFRange(location: selection.location - length, length: length)
        guard let parameter = AXValueCreate(.cfRange, &range) else { return nil }
        var textRef: CFTypeRef?
        guard AXUIElementCopyParameterizedAttributeValue(focused,
                                                         kAXStringForRangeParameterizedAttribute as CFString,
                                                         parameter, &textRef) == .success,
              let text = textRef as? String else { return nil }
        let cleaned = text.replacingOccurrences(of: "\n", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return cleaned.isEmpty ? nil : cleaned
    }

    static func charBeforeCaret(pid: pid_t) -> Character? {
        guard pid > 0, pid != getpid() else { return nil }
        let app = AXUIElementCreateApplication(pid)
        var focusedRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(app, kAXFocusedUIElementAttribute as CFString, &focusedRef) == .success,
              let focusedRef = focusedRef else { return nil }
        let focused = focusedRef as! AXUIElement

        var subrole: CFTypeRef?
        AXUIElementCopyAttributeValue(focused, kAXSubroleAttribute as CFString, &subrole)
        guard subrole as? String != kAXSecureTextFieldSubrole else { return nil }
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
