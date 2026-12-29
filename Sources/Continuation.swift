import Foundation

/// Back-to-back dictations with no typing, clicking, or app switch between
/// them read as one sentence. The next paste joins the previous one with a
/// space and sentence-aware capitalization; any user input ends the
/// continuation.
struct Continuation {
    private var previous: (revision: Int, text: String)?

    /// `next` joined onto the previous paste when `revision` is still the
    /// same input session; `nil` means the paste stands alone.
    func join(revision: Int, next: String, language: String = "en") -> String? {
        guard let previous = previous, previous.revision == revision else { return nil }
        return Self.join(previous.text, next, language)
    }

    /// True while nothing has happened since the last paste.
    func isLive(revision: Int) -> Bool { previous?.revision == revision }

    mutating func record(revision: Int, inserted: String) {
        previous = (revision, inserted)
    }

    mutating func clear() {
        previous = nil
    }

    private static func join(_ previous: String, _ next: String, _ language: String) -> String {
        let sentenceStart = endsSentence(previous) || previous.last?.isNewline == true
        var joined = next.first?.isNewline == true ? next
            : setInitialCase(next, uppercase: sentenceStart, language: language)
        if let prev = previous.last, let first = joined.first, needsJoinSpace(previous: prev, first: first) {
            joined.insert(" ", at: joined.startIndex)
        }
        return joined
    }

    private static func needsJoinSpace(previous: Character, first: Character) -> Bool {
        if previous.isWhitespace || first.isWhitespace || isOpening(previous) || isClosing(first) {
            return false
        }
        if let cjk = cjkJoinSpace(previous: previous, first: first) { return cjk }
        return true
    }

    private static func endsSentence(_ text: String) -> Bool {
        var s = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let trailing: Set<Character> = ["'", "\"", "”", "’", ")", "]", "}", "）", "】", "」", "』", "》"]
        while let last = s.last, trailing.contains(last) { s.removeLast() }
        guard let last = s.last else { return false }
        return ".?!。？！；：".contains(last)
    }

    private static func isOpening(_ c: Character) -> Bool { "([{“".contains(c) }
    private static func isClosing(_ c: Character) -> Bool { ",.?!;:)]}”".contains(c) }

    private static func setInitialCase(_ text: String, uppercase: Bool, language: String) -> String {
        guard let (index, character) = text.enumerated().first(where: { $0.element.isLetter }) else {
            return text
        }
        if uppercase && character.isLowercase {
            return replaceCharacter(text, at: index, with: String(character).uppercased(with: Locale(identifier: language)))
        }
        if !uppercase && character.isUppercase && sentenceInitialWord(text, start: index, language: language) {
            return replaceCharacter(text, at: index, with: String(character).lowercased(with: Locale(identifier: language)))
        }
        return text
    }

    private static func replaceCharacter(_ text: String, at offset: Int, with replacement: String) -> String {
        var chars = Array(text)
        chars.replaceSubrange(offset...offset, with: replacement)
        return String(chars)
    }

    /// Words that start a clause, joined in lowercase when an earlier
    /// dictation left the sentence open. Names and acronyms are untouched.
    private static let englishClauseWords: Set<String> = [
        "a", "an", "and", "as", "because", "but", "for", "if", "nor", "or", "so", "the", "then",
        "though", "to", "when", "while", "yet",
    ]
    private static let frenchClauseWords: Set<String> = [
        "alors", "avec", "car", "comme", "dans", "donc", "ensuite", "et", "lorsque", "mais", "ni",
        "ou", "où", "parce", "pour", "puis", "puisque", "quand", "que", "qui", "sans", "si", "sinon",
        "sur", "un", "une",
    ]
    private static let turkishClauseWords: Set<String> = [
        "ama", "ancak", "bile", "çünkü", "da", "de", "eğer", "fakat", "gibi", "hatta", "hem", "için", "ile",
        "ki", "lakin", "oysa", "sonra", "ve", "veya", "ya", "yani", "yoksa",
    ]
    private static let elidedClauseWords: Set<String> = ["qu", "lorsqu", "puisqu", "jusqu"]

    private static func sentenceInitialWord(_ text: String, start: Int, language: String) -> Bool {
        let chars = Array(text)
        let word = String(chars[start...].prefix { $0.isLetter || $0 == "'" || $0 == "’" })
        // An all-caps word ("UN", "OR") is an acronym, not a capitalized word.
        if word.dropFirst().contains(where: { $0.isUppercase }) { return false }
        let lower = word.lowercased(with: Locale(identifier: language))
        if language == "tr" { return turkishClauseWords.contains(lower) }
        if let cut = lower.firstIndex(where: { $0 == "'" || $0 == "’" }) {
            return elidedClauseWords.contains(String(lower[..<cut]))
        }
        return englishClauseWords.contains(lower) || frenchClauseWords.contains(lower)
    }

    private static func cjkJoinSpace(previous: Character, first: Character) -> Bool? {
        if isWidePunctuation(previous) || isWidePunctuation(first) { return false }
        if isSpaceless(previous) && isSpaceless(first) { return false }
        if (isHan(previous) && first.isASCII && first.isLetter) || (previous.isASCII && previous.isLetter && isHan(first)) {
            return false
        }
        return nil
    }

    private static func isWidePunctuation(_ c: Character) -> Bool {
        guard let scalar = c.unicodeScalars.first else { return false }
        return (0x3000...0x303F).contains(scalar.value) || (0xFF00...0xFFEF).contains(scalar.value)
    }
    private static func isHan(_ c: Character) -> Bool {
        guard let scalar = c.unicodeScalars.first else { return false }
        return (0x4E00...0x9FFF).contains(scalar.value) || (0x3400...0x4DBF).contains(scalar.value)
    }
    private static func isSpaceless(_ c: Character) -> Bool {
        guard let scalar = c.unicodeScalars.first else { return false }
        let v = scalar.value
        return isHan(c) || (0x3040...0x30FF).contains(v) || (0x31F0...0x31FF).contains(v)
    }
}

/// Spacing rules for pasting after an arbitrary character before the caret.
enum SmartSpacing {
    static func needsLeadingSpace(previous: Character, text: String) -> Bool {
        guard let first = text.first else { return false }
        if first.isWhitespace || isClosing(first) { return false }
        if let cjk = cjkJoinSpace(previous: previous, first: first) { return cjk }
        return previous.isLetter || previous.isNumber
            || ".,;:!?…)]}\"”’»".contains(previous)
    }

    private static func isClosing(_ c: Character) -> Bool { ",.?!;:)]}".contains(c) }

    private static func cjkJoinSpace(previous: Character, first: Character) -> Bool? {
        func wide(_ c: Character) -> Bool {
            guard let s = c.unicodeScalars.first else { return false }
            return (0x3000...0x303F).contains(s.value) || (0xFF00...0xFFEF).contains(s.value)
        }
        func han(_ c: Character) -> Bool {
            guard let s = c.unicodeScalars.first else { return false }
            return (0x4E00...0x9FFF).contains(s.value) || (0x3400...0x4DBF).contains(s.value)
        }
        func spaceless(_ c: Character) -> Bool {
            guard let s = c.unicodeScalars.first else { return false }
            let v = s.value
            return han(c) || (0x3040...0x30FF).contains(v) || (0x31F0...0x31FF).contains(v)
        }
        if wide(previous) || wide(first) || (spaceless(previous) && spaceless(first)) { return false }
        if (han(previous) && first.isASCII && first.isLetter) || (previous.isASCII && previous.isLetter && han(first)) {
            return false
        }
        return nil
    }
}
