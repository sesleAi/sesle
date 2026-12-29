import AppKit

/// A model of one pasted span. Never follow the cursor into other text.
struct TerminalEdit {
    enum Action: Equatable {
        case left, right, backspace, delete, wordBack, replace(Character), submit, ambiguous
    }

    static var enabled: Bool {
        get { UserDefaults.standard.object(forKey: "terminalLearning") as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: "terminalLearning") }
    }

    static func supported(_ id: String) -> Bool {
        let builtIn = ["com.superlogical.rex", "com.apple.Terminal", "com.googlecode.iterm2",
                       "com.mitchellh.ghostty", "net.kovidgoyal.kitty", "org.alacritty",
                       "com.github.wez.wezterm", "dev.warp.Warp-Stable", "co.zeit.hyper"]
        let overrides = UserDefaults.standard.dictionary(forKey: "terminalBundles") as? [String: Bool]
        return overrides?[id] ?? builtIn.contains(id)
    }

    static func correction(original: String, final: String) -> String? {
        return Vocabulary.correction(original: original, edited: final)
    }

    let original: String
    private var buffer: [Character]
    private var cursor: Int
    private var replacing = false
    private var segmentLength = 0
    private var removed = 0
    private var inserted = 0
    private(set) var valid = true

    init(_ text: String) {
        original = text
        buffer = Array(text)
        cursor = buffer.count
        valid = !text.contains(where: { $0.isNewline })
    }

    var canReplace: Bool { valid && replacing && inserted < 40 }
    var candidate: String? {
        guard valid, inserted > 0, removed > 0 else { return nil }
        return String(buffer)
    }

    // Only decode a replacement character after a bounded deletion. Ordinary
    // typing, shell commands and typing after Return are outside this path.
    func action(for event: CGEvent) -> Action {
        let key = event.getIntegerValueField(.keyboardEventKeycode)
        let flags = event.flags.intersection([.maskControl, .maskShift, .maskAlternate, .maskCommand])
        if flags.isEmpty && (key == 36 || key == 76) { return .submit }
        guard valid else { return .ambiguous }
        if flags == .maskControl && key == 13 { return .wordBack } // Ctrl-W
        guard flags.isEmpty || flags == .maskShift else { return .ambiguous }
        if flags.isEmpty {
            switch key {
            case 123: return .left
            case 124: return .right
            case 51: return .backspace
            case 117: return .delete
            default: break
            }
        }
        guard canReplace else { return .ambiguous }
        var length = 0
        var units = [UniChar](repeating: 0, count: 4)
        event.keyboardGetUnicodeString(maxStringLength: 4, actualStringLength: &length, unicodeString: &units)
        guard length == 1, let scalar = Unicode.Scalar(units[0]) else { return .ambiguous }
        return .replace(Character(scalar))
    }

    mutating func apply(_ action: Action) {
        guard valid else { return }
        switch action {
        case .left, .right:
            let next = cursor + (action == .left ? -1 : 1)
            guard (0...buffer.count).contains(next) else { valid = false; return }
            cursor = next
            replacing = false
            segmentLength = 0
        case .backspace, .delete, .wordBack:
            if segmentLength > 0 && action == .backspace {
                segmentLength -= 1
                cursor -= 1
                buffer.remove(at: cursor)
                inserted -= 1
                return
            }
            var lo = cursor
            let hi = action == .delete ? cursor + 1 : cursor
            if action == .wordBack {
                while lo > 0 && buffer[lo-1].isWhitespace { lo -= 1 }
                while lo > 0 && !buffer[lo-1].isWhitespace { lo -= 1 }
            } else if action == .backspace { lo -= 1 }
            guard lo >= 0, hi <= buffer.count, hi > lo, removed + hi - lo <= 40,
                  hi - lo < buffer.count || !original.contains(where: { $0.isWhitespace }) else { valid = false; return }
            buffer.removeSubrange(lo..<hi)
            removed += hi - lo
            replacing = true
            segmentLength = 0
            cursor = lo
        case .replace(let c):
            guard canReplace, c.isLetter || " .,?!-+#’'".contains(c) else { valid = false; return }
            buffer.insert(c, at: cursor)
            cursor += 1
            inserted += 1
            segmentLength += 1
        case .ambiguous: valid = false
        case .submit: break
        }
    }
}
