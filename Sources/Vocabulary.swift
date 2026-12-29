import AppKit
import ApplicationServices

/// One vote per verified paste. Store only replacement terms, never the audio,
/// original text, surrounding context, or application identifiers.
final class Vocabulary {
    private let defaults: UserDefaults
    private let key = "personalTerms.v1"
    private(set) var counts: [String: Int] {
        didSet { defaults.set(counts, forKey: key) }
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        counts = defaults.dictionary(forKey: key) as? [String: Int] ?? [:]
    }

    var learningEnabled: Bool {
        get { defaults.object(forKey: "learnCorrections") as? Bool ?? true }
        set { defaults.set(newValue, forKey: "learnCorrections") }
    }

    var active: [String] {
        guard learningEnabled else { return [] }
        return counts.filter { $0.value >= 3 }.keys.sorted()
    }

    func record(_ term: String) {
        guard learningEnabled else { return }
        guard counts[term] != nil || counts.count < 32 else { return }
        counts[term] = min(3, (counts[term] ?? 0) + 1)
    }

    func remove(_ term: String) { counts.removeValue(forKey: term) }

    private static func protectedWords(_ text: String) -> [String] {
        let words = normalizeWords(text.replacingOccurrences(of: "’", with: "'"))
        return words.filter { $0.contains(where: \.isNumber) || $0.hasSuffix("n't") ||
            ["no", "not", "never", "cannot", "without", "none", "nothing", "zero", "one", "two",
             "three", "four", "five", "six", "seven", "eight", "nine", "ten", "hundred", "thousand",
             "million", "billion", "plus", "minus", "eleven", "twelve", "thirteen", "fourteen",
             "fifteen", "sixteen", "seventeen", "eighteen", "nineteen", "twenty", "thirty", "forty",
             "fifty", "sixty", "seventy", "eighty", "ninety"].contains($0) }
    }

    /// Require a small replacement in an otherwise unchanged passage. Accept
    /// close spellings only when anchored by at least two unchanged words.
    static func correction(original: String, edited: String) -> String? {
        func tokens(_ s: String) -> [String] {
            s.split(whereSeparator: { $0.isWhitespace }).map {
                String($0).trimmingCharacters(in: .punctuationCharacters)
            }
        }
        let before = tokens(original), after = tokens(edited)
        let prefix = zip(before, after).prefix { $0 == $1 }.count
        let suffix = zip(before.dropFirst(prefix).reversed(), after.dropFirst(prefix).reversed())
            .prefix { $0 == $1 }.count
        let old = before.dropFirst(prefix).dropLast(suffix)
        let new = after.dropFirst(prefix).dropLast(suffix)
        guard protectedWords(original) == protectedWords(edited),
              (1...3).contains(old.count), (1...3).contains(new.count),
              new.allSatisfy({ !$0.isEmpty && $0.allSatisfy(\.isLetter) }),
              old.allSatisfy({ !$0.isEmpty && $0.allSatisfy(\.isLetter) }) else { return nil }
        let term = new.joined(separator: " ")
        guard (3...40).contains(term.count) else { return nil }
        let source = old.joined().lowercased(), target = new.joined().lowercased()
        let spelling = source == target
        // Allow recognizer spelling and word-boundary errors such as
        // “SwiftUINX code” → “SwiftUI and Xcode”. Require unchanged context.
        let shorter = min(source.count, target.count)
        let budget = old.count != new.count ? (shorter + 1) / 2 : shorter / 3
        let close = prefix + suffix >= 2 && shorter >= 4 &&
            abs(source.count - target.count) <= budget &&
            (source.first == target.first || budget == 1) &&
            editDistance(Array(source), Array(target)) <= budget
        guard spelling || close,
              !(prefix == 0 && old.count == 1 && new.count == 1 && spelling &&
                old.first?.dropFirst() == new.first?.dropFirst()) else { return nil }
        return term
    }
}

/// Restricted AX snapshot. Read only the inserted UTF-16 range and verify
/// focus, selection and document length. Unsupported/secure fields fail closed.
struct PasteSite {
    let pid: pid_t
    let field: AXUIElement
    let start: Int
    let outside: Int

    private static func attribute(_ element: AXUIElement, _ key: String) -> CFTypeRef? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, key as CFString, &value) == .success else { return nil }
        return value
    }

    static func current(_ pid: pid_t) -> PasteSite? {
        guard CaretSpacing.canRead, pid > 0, pid != getpid(),
              NSWorkspace.shared.frontmostApplication?.processIdentifier == pid else { return nil }
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 0.08)
        guard let focused = attribute(app, kAXFocusedUIElementAttribute),
              CFGetTypeID(focused) == AXUIElementGetTypeID() else { return nil }
        let field = focused as! AXUIElement
        AXUIElementSetMessagingTimeout(field, 0.08)
        guard let role = attribute(field, kAXRoleAttribute) as? String,
              [kAXTextAreaRole, kAXTextFieldRole].contains(role),
              attribute(field, kAXSubroleAttribute) as? String != kAXSecureTextFieldSubrole,
              let count = attribute(field, kAXNumberOfCharactersAttribute) as? Int,
              let value = attribute(field, kAXSelectedTextRangeAttribute),
              CFGetTypeID(value) == AXValueGetTypeID() else { return nil }
        var selection = CFRange()
        guard AXValueGetValue(value as! AXValue, .cfRange, &selection),
              selection.length == 0, count >= 0, (0...count).contains(selection.location) else { return nil }
        return PasteSite(pid: pid, field: field, start: selection.location, outside: count)
    }

    func read(length: Int) -> String? {
        guard let now = Self.current(pid), CFEqual(field, now.field) else { return nil }
        let size = now.outside - outside
        guard size > 0, abs(size - length) <= 48, (start...start+size).contains(now.start) else { return nil }
        var range = CFRange(location: start, length: size)
        var text: CFTypeRef?
        guard let param = AXValueCreate(.cfRange, &range),
              AXUIElementCopyParameterizedAttributeValue(field, kAXStringForRangeParameterizedAttribute as CFString,
                                                         param, &text) == .success else { return nil }
        return text as? String
    }
}

final class CorrectionWatch {
    private var check: (() -> Void)?
    private var expiry: Timer?
    private var debounce: Timer?

    func reset() {
        check = nil
        expiry?.invalidate()
        expiry = nil
        debounce?.invalidate()
        debounce = nil
    }

    func pasted(insertion: String, vocabulary: Vocabulary,
                read: @escaping (Int) -> String?) {
        reset()
        expiry = Timer.scheduledTimer(withTimeInterval: 20, repeats: false) { [weak self] _ in self?.reset() }
        debounce = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: false) { [weak self] _ in
            let length = insertion.utf16.count
            guard read(length) == insertion else { self?.reset(); return }
            self?.check = { [weak self] in
                guard let edited = read(length) else { self?.reset(); return }
                guard edited != insertion else { return }
                self?.reset()
                if let term = Vocabulary.correction(original: insertion, edited: edited) {
                    vocabulary.record(term)
                }
            }
        }
    }

    func input() {
        guard check != nil else { return }
        debounce?.invalidate()
        debounce = Timer.scheduledTimer(withTimeInterval: 1.2, repeats: false) { [weak self] _ in self?.check?() }
    }
}
