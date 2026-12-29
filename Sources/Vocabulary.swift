import AppKit
import Carbon.HIToolbox
import ApplicationServices

/// Persist only replacements and ranking metadata, never the original passage or app.
final class Vocabulary {
    struct Entry: Codable {
        let term: String
        let manual: Bool
        var observations: Int
        var lastSeen: Date
        var repeats: Int = 0
        /// Missing in entries saved before Turkish learning; those are English.
        var language: String? = nil
    }

    private let defaults: UserDefaults
    private let key = "personalTerms.v2"
    private let clock: () -> Date
    private let capacity: Int
    static let hintLimit = 32
    static let threshold = 3
    private(set) var entries: [String: Entry] = [:]
    /// The language of the dictation being corrected.
    var language = "en"

    static func learns(_ language: String) -> Bool { ["en", "tr"].contains(language) }
    // A process-local hash lets us reward consistent corrections without
    // keeping the misrecognition or using a persistent identifier for it.
    private var previousSource: [String: Int] = [:]

    init(defaults: UserDefaults = .standard, capacity: Int = 2000, clock: @escaping () -> Date = Date.init) {
        self.defaults = defaults
        self.capacity = capacity
        self.clock = clock
        if let data = defaults.data(forKey: key) {
            entries = (try? PropertyListDecoder().decode([String: Entry].self, from: data)) ?? [:]
        } else if let legacy = defaults.dictionary(forKey: "personalTerms.v1") as? [String: Int] {
            let now = clock()
            for (term, count) in legacy.sorted(by: { $0.key < $1.key }) {
                let id = term.lowercased()
                let old = entries[id]
                if old?.manual == true { continue }
                let manual = count == 4
                entries[id] = Entry(term: term, manual: manual,
                                    observations: manual ? 0 : (old?.observations ?? 0) + count, lastSeen: now)
            }
            persist()
            if defaults.data(forKey: key) != nil { defaults.removeObject(forKey: "personalTerms.v1") }
        }
    }

    private func persist() {
        if let data = try? PropertyListEncoder().encode(entries) {
            defaults.set(data, forKey: key)
        }
    }

    var learningEnabled: Bool {
        get { defaults.object(forKey: "learnCorrections") as? Bool ?? true }
        set { defaults.set(newValue, forKey: "learnCorrections") }
    }

    var counts: [String: Int] {
        Dictionary(uniqueKeysWithValues: entries.values.map { ($0.term, $0.observations) })
    }

    var active: [String] { hints(for: "en") }

    // Frequency decays with a 90-day half-life. A small boost for distinctive
    // spellings breaks ties without overriding strong usage evidence.
    private func importance(_ entry: Entry, at now: Date) -> Double {
        let age = max(0, now.timeIntervalSince(entry.lastSeen)) / 86400
        let distinctive = entry.term.dropFirst().contains(where: { $0.isUppercase }) || entry.term.count >= 10
        let evidence = log2(1 + Double(entry.observations)) + 0.25 * Double(min(4, entry.repeats))
        return (evidence + (distinctive ? 0.2 : 0)) * exp2(-age / 90)
    }

    func hints(for language: String, context: String = "") -> [String] {
        let learned = learningEnabled && Self.learns(language)
        let now = clock()
        let words = context.lowercased().split { $0.isWhitespace }.map {
            String($0).trimmingCharacters(in: CharacterSet(charactersIn: ".,:;!?()[]{}\""))
        }
        var phrases = Set<String>()
        for i in words.indices {
            for end in (i + 1)...min(i + 3, words.count) {
                phrases.insert(words[i..<end].joined(separator: " "))
            }
        }
        var ranked: [(entry: Entry, score: Double)] = []
        for (id, entry) in entries where entry.manual ||
            (learned && entry.language ?? "en" == language && entry.observations >= Self.threshold) {
            let boost = phrases.contains(id) ? 4.0 : 0
            ranked.append((entry, importance(entry, at: now) + boost))
        }
        ranked.sort { a, b in
            if a.entry.manual != b.entry.manual { return a.entry.manual }
            if a.score != b.score { return a.score > b.score }
            if a.entry.lastSeen != b.entry.lastSeen { return a.entry.lastSeen > b.entry.lastSeen }
            return a.entry.term < b.entry.term
        }
        return ranked.prefix(Self.hintLimit).map { $0.entry.term }
    }

    enum AddError: LocalizedError {
        case invalid, full, duplicate
        var errorDescription: String? {
            switch self {
            case .invalid: return L("Enter a word or phrase of up to 40 characters with at least one letter or number.", "En çok 40 karakterlik, içinde harf ya da rakam olan bir kelime yaz.")
            case .duplicate: return L("That term already exists. Choose another name.", "Bu kelime zaten var. Başka bir ad seç.")
            case .full: return L("Vocabulary is full of manual terms. Remove one before adding another.", "Sözlük dolu. Yenisini eklemeden önce bir kelime sil.")
            }
        }
    }

    private func makeRoom(for id: String, at now: Date) -> Bool {
        guard entries[id] == nil, entries.count >= capacity else { return true }
        let candidates = entries.filter { !$0.value.manual }
        guard let victim = candidates.min(by: { a, b in
            let left = importance(a.value, at: now), right = importance(b.value, at: now)
            if left != right { return left < right }
            if a.value.lastSeen != b.value.lastSeen { return a.value.lastSeen < b.value.lastSeen }
            return a.key < b.key
        }) else { return false }
        entries.removeValue(forKey: victim.key)
        previousSource.removeValue(forKey: victim.key)
        return true
    }

    func addManual(_ input: String, replacing original: String? = nil) throws {
        let term = input.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
        guard term.count <= 40, term.contains(where: { $0.isLetter || $0.isNumber }),
              term.rangeOfCharacter(from: .controlCharacters) == nil else { throw AddError.invalid }
        let id = term.lowercased(), now = clock()
        if let old = original?.lowercased() {
            guard entries[old] != nil else { throw AddError.invalid }
            guard old == id || entries[id] == nil else { throw AddError.duplicate }
            entries.removeValue(forKey: old)
            previousSource.removeValue(forKey: old)
        }
        guard makeRoom(for: id, at: now) else { throw AddError.full }
        entries[id] = Entry(term: term, manual: true, observations: 0, lastSeen: now)
        previousSource.removeValue(forKey: id)
        persist()
    }

    @discardableResult
    func record(_ term: String, source: String? = nil) -> Bool {
        guard learningEnabled else { return false }
        let id = term.lowercased(), now = clock()
        guard entries[id]?.manual != true else { return true }
        guard makeRoom(for: id, at: now) else { return false }
        var item = entries[id] ?? Entry(term: term, manual: false, observations: 0, lastSeen: now)
        item.observations += 1
        item.lastSeen = now
        item.language = language
        if let source {
            let fingerprint = source.lowercased().hashValue
            if previousSource[id] == fingerprint { item.repeats += 1 }
            previousSource[id] = fingerprint
        }
        entries[id] = item
        persist()
        return true
    }

    func remove(_ term: String) {
        let id = term.lowercased()
        entries.removeValue(forKey: id)
        previousSource.removeValue(forKey: id)
        persist()
    }

    // "on" (ten) and "bin" (thousand) are left out: they are common English words.
    private static let turkishProtected: Set<String> = [
        "değil", "yok", "hayır", "hiç", "hiçbir", "asla", "sakın", "sıfır", "bir", "iki", "üç", "dört", "beş",
        "altı", "yedi", "sekiz", "dokuz", "yirmi", "otuz", "kırk", "elli", "altmış", "yetmiş", "seksen",
        "doksan", "yüz", "milyon", "milyar", "yarım", "buçuk", "çeyrek", "artı", "eksi",
    ]

    /// "geldi" → "gelmedi" changes the meaning, not the spelling.
    static func flipsTurkishNegation(_ a: String, _ b: String) -> Bool {
        let locale = Locale(identifier: "tr_TR")
        let one = Array(a.lowercased(with: locale)), two = Array(b.lowercased(with: locale))
        let short = one.count < two.count ? one : two, long = one.count < two.count ? two : one
        guard long.count == short.count + 2, short.count >= 3 else { return false }
        for i in 2...short.count where long[i] == "m" && "aeıiuü".contains(long[i + 1]) {
            if Array(long[..<i]) + Array(long[(i + 2)...]) == short { return true }
        }
        return false
    }

    private static func protectedWords(_ text: String) -> [String] {
        let words = normalizeWords(text.replacingOccurrences(of: "’", with: "'"))
        return words.filter { $0.contains(where: \.isNumber) || $0.hasSuffix("n't") ||
            ["no", "not", "never", "cannot", "without", "none", "nothing", "zero", "one", "two",
             "three", "four", "five", "six", "seven", "eight", "nine", "ten", "hundred", "thousand",
             "million", "billion", "plus", "minus", "eleven", "twelve", "thirteen", "fourteen",
             "fifteen", "sixteen", "seventeen", "eighteen", "nineteen", "twenty", "thirty", "forty",
             "fifty", "sixty", "seventy", "eighty", "ninety"].contains($0) || turkishProtected.contains($0) }
    }

    typealias Change = (source: String, term: String)

    /// Align unchanged words and examine each gap separately. A pure insertion
    /// or deletion has an empty side and cannot become a vocabulary hint.
    static func changes(original: String, edited: String) -> [Change] {
        func tokens(_ text: String) -> [String] {
            let edges = CharacterSet(charactersIn: ".,…:;!?()[]{}\"“”")
            return text.split(whereSeparator: { $0.isWhitespace }).map {
                String($0).trimmingCharacters(in: edges)
            }.filter { !$0.isEmpty }
        }
        let before = tokens(original), after = tokens(edited)
        guard !before.isEmpty, !after.isEmpty, before != after else { return [] }
        let sensitive: Set<String> = ["password", "passcode", "secret", "token", "credential", "apikey", "otp", "bearer",
                                      "şifre", "şifrem", "şifresi", "parola", "parolam", "parolası"]
        for text in [original, edited] {
            let words = normalizeWords(text)
            guard sensitive.isDisjoint(with: words),
                  !words.joined(separator: " ").contains("api key") else { return [] }
        }

        let diff = after.difference(from: before)
        var removed = IndexSet(), inserted = IndexSet()
        for edit in diff {
            switch edit {
            case .remove(let i, _, _): removed.insert(i)
            case .insert(let j, _, _): inserted.insert(j)
            }
        }
        let shared = before.count - removed.count
        // A few coincidental matches in an otherwise unrelated prompt
        // shouldn't turn a rewrite into a collection of small corrections.
        if shared == 0 {
            guard before.count == 1 || before.joined().lowercased() == after.joined().lowercased() else { return [] }
        } else if shared * 3 < min(before.count, after.count) { return [] }

        var results = [Change]()
        var i = 0, j = 0
        while i < before.count || j < after.count {
            let oldStart = i, newStart = j
            while removed.contains(i) { i += 1 }
            while inserted.contains(j) { j += 1 }
            if let change = replacement(before[oldStart..<i], after[newStart..<j]) {
                results.append(change)
            }
            // The next pair is a matched word, or both arrays are exhausted.
            i += 1
            j += 1
        }
        // One shared word between two rewritten spans is weak evidence.
        if shared == 1 && results.count > 1 { return [] }
        return results
    }

    private static func replacement(_ old: ArraySlice<String>, _ new: ArraySlice<String>) -> Change? {
        guard (1...3).contains(old.count), (1...3).contains(new.count) else { return nil }
        let source = old.joined(separator: " ")
        let term = new.joined(separator: " ")
        func safeWord(_ word: String) -> Bool {
            word.contains(where: { $0.isLetter }) && word.count <= 30 &&
                word.allSatisfy { $0.isLetter || "-'’+#".contains($0) }
        }
        guard (2...40).contains(term.count), old.allSatisfy(safeWord), new.allSatisfy(safeWord),
              protectedWords(source) == protectedWords(term), !flipsTurkishNegation(source, term) else { return nil }
        if old.startIndex == 0, old.count == 1, new.count == 1,
           source.lowercased() == term.lowercased(), source.dropFirst() == term.dropFirst() {
            return nil
        }
        return (source, term)
    }

    static func correction(original: String, edited: String) -> String? {
        changes(original: original, edited: edited).first?.term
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

    static func secureField(_ pid: pid_t) -> Bool {
        if IsSecureEventInputEnabled() { return true }
        guard CaretSpacing.canRead else { return false }
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 0.08)
        guard let focused = attribute(app, kAXFocusedUIElementAttribute),
              CFGetTypeID(focused) == AXUIElementGetTypeID() else { return false }
        let field = focused as! AXUIElement
        AXUIElementSetMessagingTimeout(field, 0.08)
        return attribute(field, kAXSubroleAttribute) as? String == kAXSecureTextFieldSubrole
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
    private var counted = Set<String>()
    private var check: (() -> Void)?
    private var expiry: Timer?
    private var debounce: Timer?

    // Never log the dictated text, the correction, or the application name.
    var onStatus: ((String) -> Void)?
    private(set) var status: String? {
        didSet { if let status, status != oldValue { onStatus?(status) } }
    }
    private var terminal: TerminalEdit?
    private var terminalPID: pid_t?
    private var hooks: [PromptHook] = []
    private var submitted = false
    private var deadline: TimeInterval = 0
    private let foreground: () -> pid_t?
    private let hookPath: String
    private var agents: [CodingAgent] = []

    init(hookPath: String = PromptHook.path,
         foreground: @escaping () -> pid_t? = { NSWorkspace.shared.frontmostApplication?.processIdentifier }) {
        self.hookPath = hookPath
        self.foreground = foreground
    }

    static func editingTime(for text: String) -> TimeInterval {
        let words = text.split(whereSeparator: { $0.isWhitespace }).count
        return min(120, 20 + ceil(Double(max(0, words - 10)) / 2))
    }

    private func startWindow(for text: String) {
        let seconds = Self.editingTime(for: text)
        deadline = ProcessInfo.processInfo.systemUptime + seconds
        expiry = Timer.scheduledTimer(withTimeInterval: seconds, repeats: false) { [weak self] _ in
            guard let self else { return }
            self.reset(self.counted.isEmpty ? "No correction within \(Int(seconds)) seconds" : self.status)
        }
    }

    func pastedInTerminal(_ text: String, pid: pid_t, agents: [CodingAgent] = [.codex]) {
        reset()
        self.agents = agents
        terminal = TerminalEdit(text)
        terminalPID = pid
        startWindow(for: text)
        status = "Watching terminal edits"
    }

    // A standalone agent can submit via a button. Listen only for its plugin
    // during the lifetime of this paste, without interpreting keyboard input.
    func pastedInAgent(_ text: String, pid: pid_t, agent: CodingAgent, vocabulary: Vocabulary) {
        reset()
        status = "Waiting for \(agent.name) submission"
        hooks = [PromptHook(path: path(for: agent)) { [weak self] prompt in
            guard let self, self.foreground() == pid, vocabulary.learningEnabled else { return }
            self.accept(original: text, edited: prompt, source: agent.name, vocabulary: vocabulary)
        }].compactMap { $0 }
        guard !hooks.isEmpty else { reset("Agent verification unavailable"); return }
        startWindow(for: text)
    }

    private func path(for agent: CodingAgent) -> String {
        if agent == .codex { return hookPath }
        return URL(fileURLWithPath: hookPath).deletingLastPathComponent().appendingPathComponent(agent.rawValue + ".sock").path
    }

    // Called synchronously on the event tap's main run loop. Do no IPC or
    // text-field reads here. Once Return arrives, stop interpreting input.
    func terminalEvent(_ event: CGEvent?, vocabulary: Vocabulary) {
        guard let edit = terminal, !submitted else { return }
        guard ProcessInfo.processInfo.systemUptime < deadline, !IsSecureEventInputEnabled(),
              foreground() == terminalPID else {
            reset()
            return
        }
        let action = event.map { edit.action(for: $0) } ?? .ambiguous
        debounce?.invalidate()
        if action == .submit {
            submitted = true
            expiry?.invalidate()
            DispatchQueue.main.async { [weak self] in
                guard let self, self.submitted else { return }
                self.awaitPrompt(vocabulary)
            }
        } else {
            terminal?.apply(action)
            if terminal?.valid == false {
                status = "Waiting for agent submission"
            } else if terminal?.candidate != nil {
                debounce = Timer.scheduledTimer(withTimeInterval: 1.5, repeats: false) { [weak self] _ in
                    guard let self, !self.submitted, let current = self.terminal,
                          self.foreground() == self.terminalPID, vocabulary.learningEnabled,
                          let text = current.candidate else { return }
                    self.observe(original: current.original, edited: text, source: "Terminal", vocabulary: vocabulary)
                }
            }
        }
    }

    private func awaitPrompt(_ vocabulary: Vocabulary) {
        hooks = agents.compactMap { agent in
            PromptHook(path: path(for: agent)) { [weak self] prompt in
                self?.finishTerminal(prompt: prompt, agent: agent, vocabulary: vocabulary)
            }
        }
        status = hooks.isEmpty ? "Checking terminal edit" : "Waiting for agent verification"
        let grace: TimeInterval = terminal?.candidate == nil && !hooks.isEmpty ? 2 : 0.8
        expiry = Timer.scheduledTimer(withTimeInterval: grace, repeats: false) { [weak self] _ in
            self?.finishTerminal(prompt: nil, vocabulary: vocabulary)
        }
    }

    private func finishTerminal(prompt: String?, agent: CodingAgent? = nil, vocabulary: Vocabulary) {
        guard let edit = terminal, submitted, vocabulary.learningEnabled,
              foreground() == terminalPID else { reset(); return }
        guard let text = prompt ?? edit.candidate else {
            reset(hooks.isEmpty ? "No verifiable terminal edit" : "No prompt received — check agent hook permissions")
            return
        }
        accept(original: edit.original, edited: text, source: agent?.name ?? "Terminal", vocabulary: vocabulary)
    }

    // Rechecking after a pause or on submission must not count a term twice.
    @discardableResult
    private func observe(original: String, edited: String, source: String, vocabulary: Vocabulary) -> Bool {
        let changes = Vocabulary.changes(original: original, edited: edited)
        guard !changes.isEmpty else { return false }
        for change in changes where !counted.contains(change.term.lowercased()) {
            guard vocabulary.record(change.term, source: change.source) else {
                status = "Vocabulary full"
                return true
            }
            counted.insert(change.term.lowercased())
        }
        let label = source.isEmpty ? "Correction" : source + " correction"
        status = counted.count == 1 ? label + " recorded" : "\(counted.count) corrections recorded"
        return true
    }

    private func accept(original: String, edited: String, source: String, vocabulary: Vocabulary) {
        if observe(original: original, edited: edited, source: source, vocabulary: vocabulary) {
            reset(status)
        } else {
            reset(original == edited ? "Text unchanged" : "Edit did not qualify")
        }
    }

    func reset(_ reason: String? = nil) {
        if let reason { status = reason }
        else if expiry != nil && counted.isEmpty { status = "Edit check cancelled" }
        counted.removeAll()
        terminal = nil
        terminalPID = nil
        hooks.removeAll()
        agents.removeAll()
        submitted = false
        check = nil
        expiry?.invalidate()
        expiry = nil
        debounce?.invalidate()
        debounce = nil
    }

    func pasted(insertion: String, vocabulary: Vocabulary,
                read: @escaping (Int) -> String?) {
        reset()
        status = "Verifying pasted text"
        startWindow(for: insertion)
        debounce = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: false) { [weak self] _ in
            let length = insertion.utf16.count
            guard read(length) == insertion else { self?.reset("Could not verify pasted text"); return }
            self?.status = "Watching for edits"
            self?.check = { [weak self] in
                guard let edited = read(length) else { self?.status = "Could not verify edited text"; return }
                guard edited != insertion else { return }
                guard let self else { return }
                if !self.observe(original: insertion, edited: edited, source: "", vocabulary: vocabulary) {
                    self.status = "Waiting for a complete correction"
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
