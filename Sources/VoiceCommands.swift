import Foundation

/// Turkish punctuation and layout commands spoken inside a dictation.
///
/// The recogniser already punctuates on its own, so the risk is not a missed
/// command but a word that was meant literally ("önemli bir nokta", "kafamda
/// soru işareti var"). Words with an everyday meaning therefore count as a
/// command only when the recogniser heard a pause on both sides of them.
enum VoiceCommands {
    enum Result: Equatable {
        case text(String)
        case undo
    }

    private struct Command {
        let words: [String]
        let output: String
        let needsPause: Bool
    }

    // Longer phrases come first.
    private static let commands = [
        Command(words: ["iki", "nokta", "üst", "üste"], output: ":", needsPause: false),
        Command(words: ["yeni", "paragraf"], output: "\n\n", needsPause: false),
        Command(words: ["yeni", "satır"], output: "\n", needsPause: false),
        Command(words: ["noktalı", "virgül"], output: ";", needsPause: false),
        Command(words: ["soru", "işareti"], output: "?", needsPause: true),
        Command(words: ["ünlem", "işareti"], output: "!", needsPause: true),
        Command(words: ["üç", "nokta"], output: "…", needsPause: true),
        Command(words: ["virgül"], output: ",", needsPause: false),
        Command(words: ["nokta"], output: ".", needsPause: true),
    ]

    private static let undoPhrases: Set<String> = ["geri al", "bunu sil", "son cümleyi sil"]

    /// "Virgül koymayı unutma" and "yeni satır ekle" talk about the thing.
    private static let literalFollowers = ["koy", "ekle", "aç", "kullan", "yaz", "gir", "işaret", "başla", "sil"]

    private static let turkish = Locale(identifier: "tr_TR")
    private static let marks = CharacterSet(charactersIn: ".,;:!?…")

    static func supports(_ language: String) -> Bool { language == "tr" }

    static func apply(_ text: String, language: String) -> Result {
        guard supports(language) else { return .text(text) }
        let tokens = text.split(whereSeparator: { $0.isWhitespace }).map(String.init)
        let cores = tokens.map(core)
        if undoPhrases.contains(cores.joined(separator: " ")) { return .undo }

        var output = ""
        var capitalize = false
        var i = 0
        while i < tokens.count {
            if let command = commands.first(where: { matches($0, at: i, tokens: tokens, cores: cores, output: output) }) {
                let last = tokens[i + command.words.count - 1]
                if command.output.hasPrefix("\n") {
                    output += command.output
                    capitalize = true
                } else {
                    // The spoken mark replaces the one the recogniser guessed.
                    while let c = output.unicodeScalars.last, marks.contains(c) { output.unicodeScalars.removeLast() }
                    output += command.output
                    capitalize = ".?!…".contains(command.output)
                    // "Merhaba. Virgül. Nasılsın" continues in lowercase.
                    if !capitalize, ".!?".contains(last.last ?? " "), i + command.words.count < tokens.count {
                        let next = i + command.words.count
                        output += " " + lowerFirst(tokens[next])
                        i = next + 1
                        continue
                    }
                }
                i += command.words.count
                continue
            }
            if !output.isEmpty, output.last?.isNewline != true { output += " " }
            output += capitalize ? upperFirst(tokens[i]) : tokens[i]
            capitalize = false
            i += 1
        }
        return .text(output)
    }

    private static func matches(_ command: Command, at i: Int, tokens: [String], cores: [String], output: String) -> Bool {
        let end = i + command.words.count
        guard end <= tokens.count, Array(cores[i..<end]) == command.words else { return false }
        // A mark inside the phrase means a pause, so these were separate words.
        guard !tokens[i..<(end - 1)].contains(where: endsWithMark) else { return false }
        if command.needsPause {
            guard i > 0, let before = output.last, endsWithMark(String(before)), endsWithMark(tokens[end - 1]) else { return false }
            return true
        }
        guard end < tokens.count, !endsWithMark(tokens[end - 1]) else { return true }
        return !literalFollowers.contains { cores[end].hasPrefix($0) }
    }

    private static func core(_ token: String) -> String {
        token.trimmingCharacters(in: .punctuationCharacters).lowercased(with: turkish)
    }

    private static func endsWithMark(_ token: String) -> Bool {
        token.unicodeScalars.last.map(marks.contains) ?? false
    }

    private static func upperFirst(_ word: String) -> String {
        word.prefix(1).uppercased(with: turkish) + word.dropFirst()
    }

    /// Leaves acronyms and suffixed names ("TBMM", "Ankara'da") alone.
    private static func lowerFirst(_ word: String) -> String {
        guard !word.contains("'"), !word.contains("’"), !word.dropFirst().contains(where: \.isUppercase) else { return word }
        return word.prefix(1).lowercased(with: turkish) + word.dropFirst()
    }
}
