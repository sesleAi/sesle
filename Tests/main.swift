import Foundation
import AppKit

func check(_ condition: @autoclosure () -> Bool, _ label: String) {
    if !condition() { fatalError(label) }
}

func testVocabulary() {
    func term(_ old: String, _ new: String) -> String? {
        Vocabulary.correction(original: old, edited: new)
    }
    check(term("Open tiny dictate.", "Open TinyDictate.") == "TinyDictate", "spelling")
    check(term("Open github", "Open GitHub") == "GitHub", "capitalization")
    let a = "Change the maneuver icon."
    let b = "Change the menu bar icon."
    check(term("Open Xcod today", "Open Xcode today") == "Xcode", "close spelling")
    check(term("Open Xcod", "Open Xcode") == "Xcode", "short dictation")
    check(term("Set this to four", "Set this to tour") == nil, "quantity")
    check(term("I never agree", "I lever agree") == nil, "negation")
    check(term(a, b) == "menu bar", "word boundary correction")
    check(term("Improve the influence latency", "Improve the inference latency") == "inference", "similar word")
    check(term("Change the maneuver icon.", "Change the background icon.") == "background", "whole word substitution")
    check(term(a, "Delete the file.") == nil, "change of mind")
    check(term(a, "") == nil, "deletion")
    check(term(a, a + " And keep typing.") == nil, "new typing")
    check(term(a, "Change the 123 icon.") == nil, "digits")
    check(term("Thank you.", "thank you.") == nil, "sentence case")
    let name = "TinyDictateTests." + UUID().uuidString
    let defaults = UserDefaults(suiteName: name)!
    defer { defaults.removePersistentDomain(forName: name) }
    let vocabulary = Vocabulary(defaults: defaults)
    check(vocabulary.learningEnabled, "automatic by default")
    vocabulary.learningEnabled = false
    let disabled = Vocabulary(defaults: defaults)
    disabled.record("Ignored")
    check(!disabled.learningEnabled && disabled.counts.isEmpty, "explicit opt-out survives restart")
    vocabulary.learningEnabled = true
    vocabulary.record("TinyDictate")
    vocabulary.record("TinyDictate")
    check(vocabulary.active.isEmpty, "pending")
    vocabulary.record("TinyDictate")
    check(Vocabulary(defaults: defaults).active == ["TinyDictate"], "persisted")
    vocabulary.learningEnabled = false
    check(vocabulary.active.isEmpty, "disable biasing")
    vocabulary.learningEnabled = true
    vocabulary.remove("TinyDictate")
    check(Vocabulary(defaults: defaults).counts.isEmpty, "forget")
    let watch = CorrectionWatch()
    var field: String? = "Open tiny dictate."
    func wait(_ seconds: Double) { RunLoop.current.run(until: Date(timeIntervalSinceNow: seconds)) }
    func paste() {
        watch.pasted(insertion: "Open tiny dictate.", vocabulary: vocabulary) { _ in field }
        wait(0.35)
    }
    paste()
    field = "Open TinyDictate."
    watch.input()
    watch.input()
    wait(1.35)
    check(watch.status == "Correction recorded", "recorded status")
    check(vocabulary.counts["TinyDictate"] == 1, "only one observation per paste")
    watch.input()
    wait(1.35)
    check(vocabulary.counts["TinyDictate"] == 1, "cannot count one paste twice")
    paste() // initial field no longer matches the insertion
    watch.input()
    wait(1.35)
    check(watch.status == "Could not verify pasted text", "unverified status")
    check(vocabulary.counts["TinyDictate"] == 1, "unverified paste")
    field = "Open tiny dictate."
    paste()
    field = "Open TinyDictate."
    watch.input()
    watch.reset()
    wait(1.35)
    check(vocabulary.counts["TinyDictate"] == 1, "cancelled observation")
    let raw = "Implement this using SwiftUINX code?"
    for i in 1...3 {
        field = raw
        watch.pasted(insertion: raw, vocabulary: vocabulary) { _ in field }
        wait(0.35)
        field = "Implement this using SwiftUI and Xcode?"
        watch.input()
        wait(1.35)
        check(vocabulary.active == (i == 3 ? ["SwiftUI and Xcode"] : []), "automatic activation")
    }
    for i in 0...40 { vocabulary.record("term\(i)") }
    check(vocabulary.counts.count == 43, "storage exceeds hint count")
}

testVocabulary()
print("Vocabulary tests passed")

func testTerminal() {
    check(TerminalEdit.supported("com.superlogical.rex"), "Rex")
    check(!TerminalEdit.supported("com.apple.Safari"), "no global fallback")
    var edit = TerminalEdit("Change the maneuver icon.")
    for _ in " icon." { edit.apply(.left) }
    edit.apply(.wordBack)
    for c in "menu bar" { edit.apply(.replace(c)) }
    check(edit.candidate == "Change the menu bar icon.", "replace word")
    check(TerminalEdit.correction(original: edit.original, final: edit.candidate!) == "menu bar", "learn phrase")
    edit.apply(.ambiguous)
    check(edit.candidate == nil && !edit.canReplace, "ambiguous edit discarded")
    var tail = TerminalEdit("Please open Xcod")
    tail.apply(.backspace)
    for c in "dx" { tail.apply(.replace(c)) }
    tail.apply(.backspace)
    tail.apply(.replace("e"))
    check(tail.candidate == "Please open Xcode", "fix typo while replacing")
    var forward = TerminalEdit("Please open Xcodx")
    forward.apply(.left)
    forward.apply(.delete)
    forward.apply(.replace("e"))
    check(forward.candidate == "Please open Xcode", "forward delete")
    var typing = TerminalEdit("Please open Xcode")
    typing.apply(.replace("a"))
    check(!typing.valid, "append ignored")
    var outside = TerminalEdit("Please open Xcode")
    outside.apply(.right)
    check(!outside.valid, "out of bounds")
    check(TerminalEdit.correction(original: "Please open Xcod", final: "Delete the file") == nil, "rewrite")
    check(TerminalEdit.correction(original: "Please open Xcod", final: "Please open Xcode") == "Xcode", "hook")
    check(TerminalEdit.correction(original: "Change to five", final: "Change to fire") == nil, "numbers")
    check(TerminalEdit.correction(original: "Open tiny dictate", final: "Open TinyDictate") == "TinyDictate", "short anchor")
    let folder = "/private/tmp/td-" + UUID().uuidString
    let path = folder + "/test.sock"
    var received = [String]()
    var server: PromptHook? = PromptHook(path: path) { received.append($0) }
    check(server != nil, "private receiver")
    PromptHook.send(Data(#"{"hook_event_name":"Stop","prompt":"ignored"}"#.utf8), path: path)
    PromptHook.send(Data(#"{"hook_event_name":"UserPromptSubmit","prompt":"Please open Xcode"}"#.utf8), path: path)
    RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.2))
    check(received == ["Please open Xcode"], "local submission")
    server = nil
    check(!FileManager.default.fileExists(atPath: path), "socket teardown")
    try? FileManager.default.removeItem(atPath: folder)
}

testTerminal()
print("Terminal and prompt hook tests passed")

func testSubmission() throws {
    let folder = URL(fileURLWithPath: "/private/tmp/td-" + UUID().uuidString)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
    defer { try? FileManager.default.removeItem(at: folder) }
    let config = folder.appendingPathComponent("hooks.json")
    try Data(#"{"hooks":{"SessionStart":[],"UserPromptSubmit":[{"hooks":[{"type":"command","command":"true"}]}]}}"#.utf8).write(to: config)
    try AgentIntegrations().updateJSON(at: config, agent: .codex, enabled: true)
    try AgentIntegrations().updateJSON(at: config, agent: .codex, enabled: true)
    let object = try JSONSerialization.jsonObject(with: Data(contentsOf: config)) as! [String: Any]
    let events = object["hooks"] as! [String: Any]
    check(events["SessionStart"] != nil && (events["UserPromptSubmit"] as! [Any]).count == 2, "preserve and deduplicate")
    let path = folder.appendingPathComponent("hook.sock").path
    let name = "Test."+UUID().uuidString
    let defaults = UserDefaults(suiteName: name)!
    defer { defaults.removePersistentDomain(forName: name) }
    let vocabulary = Vocabulary(defaults: defaults)
    var pid: pid_t = 77
    let watch = CorrectionWatch(hookPath: path) { pid }
    func wait(_ t: Double) { RunLoop.current.run(until: Date(timeIntervalSinceNow: t)) }
    func key(_ code: CGKeyCode, _ letter: UInt16? = nil) {
        let event = CGEvent(keyboardEventSource: nil, virtualKey: code, keyDown: true)!
        event.flags = []
        if let letter { event.keyboardSetUnicodeString(stringLength: 1, unicodeString: [letter]) }
        watch.terminalEvent(event, vocabulary: vocabulary)
    }
    for i in 1...3 {
        watch.pastedInTerminal("Please open Xcod", pid: 77)
        if i == 2 { watch.terminalEvent(nil, vocabulary: vocabulary) }
        else { key(51); key(2,100); key(14,101) }
        key(36)
        wait(0.1)
        if i != 3 {
            PromptHook.send(Data(#"{"hook_event_name":"UserPromptSubmit","prompt":"Please open Xcode"}"#.utf8), path: path)
        }
        wait(0.95)
        // Allow the asynchronous hook callback or terminal timer to drain on busy CI hosts.
        let deadline = Date(timeIntervalSinceNow: 1.5)
        while (vocabulary.counts["Xcode"] ?? 0) < i && Date() < deadline { wait(0.05) }
        check(vocabulary.counts["Xcode"] == i, "single vote per submission (attempt \(i), \(watch.status ?? "no status"))")
        check(watch.status == (i == 3 ? "Terminal correction recorded" : "Codex CLI correction recorded"), "correct route")
    }
    check(vocabulary.active == ["Xcode"], "terminal activation")
    watch.pastedInTerminal("Please open Xcod", pid: 77)
    pid = 88
    key(51)
    check(watch.status == "Edit check cancelled", "focus changed")
}
try testSubmission()
print("Submission and configuration tests passed")

func testManualTerms() throws {
    let name = "TinyDictateManual." + UUID().uuidString
    let defaults = UserDefaults(suiteName: name)!
    defer { defaults.removePersistentDomain(forName: name) }
    let vocabulary = Vocabulary(defaults: defaults)
    vocabulary.record("swiftui")
    try vocabulary.addManual("  SwiftUI  ")
    try vocabulary.addManual("SwiftUI")
    try vocabulary.addManual("Caliper  Dynamics")
    vocabulary.record("swiftui")
    vocabulary.record("SwiftUI")
    check(vocabulary.counts.count == 2, "promote and deduplicate")
    vocabulary.learningEnabled = false
    try vocabulary.addManual("C++")
    let restored = Vocabulary(defaults: defaults, capacity: 32)
    check(restored.active.sorted() == ["C++", "Caliper Dynamics", "SwiftUI"], "manual terms stay active")
    check(restored.hints(for: "uk") == restored.active, "manual hints across languages")
    for input in ["   ", "!!!", String(repeating: "x", count: 41), "a\u{0}b"] {
        do { try restored.addManual(input); fatalError("invalid term") }
        catch Vocabulary.AddError.invalid {}
    }
    restored.remove("C++")
    for i in 1...30 { try restored.addManual("Project \(i)") }
    try restored.addManual("SwiftUI")
    do { try restored.addManual("Extra"); fatalError("capacity") }
    catch Vocabulary.AddError.full {}
    check(restored.active.count == 32 && !restored.active.contains("C++"), "manual removal and capacity")
}
try testManualTerms()
print("Manual vocabulary tests passed")

func testIntegrations() throws {
    let root = URL(fileURLWithPath: "/private/tmp/td-" + UUID().uuidString)
    let fm = FileManager.default
    try fm.createDirectory(at: root, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
    defer { try? fm.removeItem(at: root) }
    var integrations = AgentIntegrations()
    integrations.home = root
    integrations.environment = [:]
    integrations.resources = URL(fileURLWithPath: fm.currentDirectoryPath).appendingPathComponent("Resources/Integrations")
    for agent in [CodingAgent.codex, .claude, .gemini, .pi] {
        check(!integrations.configured(agent), "initial state")
        let url = integrations.location(agent)
        if agent != .pi {
            try fm.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data(#"{"theme":"light","hooks":{"Stop":[]}}"#.utf8).write(to: url)
        }
        try integrations.set(agent, enabled: true)
        try integrations.set(agent, enabled: true)
        check(integrations.configured(agent), "installed")
        try integrations.set(agent, enabled: false)
        check(!integrations.configured(agent), "removed")
        if agent != .pi {
            let json = try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as! [String: Any]
            let hooks = json["hooks"] as! [String: Any]
            check(json["theme"] as? String == "light" && hooks.count == 1 && hooks["Stop"] != nil, "preserve settings")
        }
    }
    let bad = integrations.location(.claude)
    try Data("malformed".utf8).write(to: bad)
    do { try integrations.set(.claude, enabled: true); fatalError("overwrote malformed JSON") } catch {}
    let contents = try String(contentsOf: bad, encoding: .utf8)
    check(contents == "malformed", "unchanged JSON")
    let name = "Integration." + UUID().uuidString
    let defaults = UserDefaults(suiteName: name)!
    defer { defaults.removePersistentDomain(forName: name) }
    let vocabulary = Vocabulary(defaults: defaults)
    let hook = root.appendingPathComponent("codex.sock").path
    let watch = CorrectionWatch(hookPath: hook) { 77 }
    for (index, agent) in CodingAgent.allCases.enumerated() {
        if agent == .antigravity {
            watch.pastedInAgent("Please open Xcod", pid: 77, agent: agent, vocabulary: vocabulary)
        } else {
            watch.pastedInTerminal("Please open Xcod", pid: 77, agents: [agent])
            let enter = CGEvent(keyboardEventSource: nil, virtualKey: 36, keyDown: true)!
            enter.flags = []
            watch.terminalEvent(enter, vocabulary: vocabulary)
            RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.05))
        }
        let socket = root.appendingPathComponent(agent.rawValue + ".sock").path
        let input = try JSONSerialization.data(withJSONObject: ["hook_event_name":agent.event,"prompt":"Please open Xcode"])
        PromptHook.send(input, path: socket, event: agent.event)
        RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.1))
        check(watch.status == agent.name + " correction recorded", "agent routing")
        check(vocabulary.counts["Xcode"] == index+1, "shared voting")
        check(!fm.fileExists(atPath: socket), "closed receiver")
    }
}
try testIntegrations()
print("Five agent routing and configuration tests passed")

func testEditing() throws {
    let name = "Edit." + UUID().uuidString
    let defaults = UserDefaults(suiteName: name)!
    defer { defaults.removePersistentDomain(forName: name) }
    let v = Vocabulary(defaults: defaults)
    v.record("SwiftUi")
    try v.addManual("SwiftUI", replacing: "SwiftUi")
    check(v.active == ["SwiftUI"], "edit pending term")
    try v.addManual("Xcode")
    do { try v.addManual("XCODE", replacing: "SwiftUI"); fatalError("duplicate") }
    catch Vocabulary.AddError.duplicate {}
    do { try v.addManual("  ", replacing: "SwiftUI"); fatalError("invalid edit") }
    catch Vocabulary.AddError.invalid {}
    check(v.counts.count == 2 && v.active.contains("SwiftUI"), "failed edits are atomic")
    for i in 1...30 { try v.addManual("Name \(i)") }
    try v.addManual("Rex", replacing: "SwiftUI")
    let saved = Vocabulary(defaults: defaults)
    check(saved.active.count == 32 && saved.active.contains("Rex") && !saved.active.contains("SwiftUI"), "edit at capacity")
    for (count, seconds) in [(1,20), (10,20), (11,21), (50,40), (100,65), (400,120)] {
        let text = String(repeating: "word  ", count: count)
        check(CorrectionWatch.editingTime(for: text) == Double(seconds), "editing window")
    }
}

try testEditing()
print("Vocabulary edits and adaptive timing tests passed")

func testInstalledAgents() throws {
    let root = URL(fileURLWithPath: "/private/tmp/td-" + UUID().uuidString)
    let fm = FileManager.default
    defer { try? fm.removeItem(at: root) }
    var integrations = AgentIntegrations()
    integrations.home = root
    integrations.environment = [:]
    try integrations.set(.gemini, enabled: true)
    func found() -> [CodingAgent] { integrations.installedAgents(in: [root.path], applications: [root]) }
    check(integrations.configured(.gemini) && found().isEmpty, "stale settings ignored")
    let binary = root.appendingPathComponent("pi")
    try Data("#!/bin/sh\n".utf8).write(to: binary)
    try fm.createDirectory(at: root.appendingPathComponent("claude"), withIntermediateDirectories: false)
    check(found().isEmpty, "ignore nonexecutables and directories")
    try fm.setAttributes([.posixPermissions: 0o700], ofItemAtPath: binary.path)
    check(found() == [.pi], "installed CLI without configuration")
    try fm.removeItem(at: binary)
    check(found().isEmpty, "rescan removes uninstalled CLI")
}
try testInstalledAgents()
print("Installed agent detection tests passed")

func testNameCorrection() throws {
    let name = "NameEdit." + UUID().uuidString
    let defaults = UserDefaults(suiteName: name)!
    defer { defaults.removePersistentDomain(forName: name) }
    let vocabulary = Vocabulary(defaults: defaults)
    let original = "My name is Kaustub Paul."
    let edited = "My name is Kaustab Pal."
    check(TerminalEdit.correction(original: original, final: edited) == "Kaustab Pal", "two-word correction")
    let shared = "My name is Costa Pal."
    check(TerminalEdit.correction(original: shared, final: edited) == "Kaustab", "only changed word")
    check(TerminalEdit.correction(original: shared, final: "My name is Alice Pal.") == "Alice", "different name")
    check(TerminalEdit.correction(original: "My name is Costa.", final: "My name is Kaustab.") == "Kaustab", "no shared surname")
    check(TerminalEdit.correction(original: "My name is Costa Pal.", final: "My name is Kaustab Smith.") == "Kaustab Smith", "two-word replacement")
    check(TerminalEdit.correction(original: "Change the costa setting", final: "Change the kaustab setting") == "kaustab", "ordinary words too")
    let watch = CorrectionWatch { 77 }
    func wait(_ duration: Double) { RunLoop.current.run(until: Date(timeIntervalSinceNow: duration)) }
    func key(_ code: CGKeyCode, _ letter: UInt16? = nil) {
        let event = CGEvent(keyboardEventSource: nil, virtualKey: code, keyDown: true)!
        event.flags = []
        if let letter { event.keyboardSetUnicodeString(stringLength: 1, unicodeString: [letter]) }
        watch.terminalEvent(event, vocabulary: vocabulary)
    }
    watch.pastedInTerminal(original, pid: 77, agents: [])
    for _ in "l." { key(123) }
    key(51) // Paul -> Pal
    for _ in "b Pa" { key(123) }
    key(51)
    key(0, 97) // Kaustub -> Kaustab
    wait(1.7)
    check(vocabulary.counts["Kaustab Pal"] == 1, "two separate edits before submission")
    key(36)
    wait(0.95)
    check(vocabulary.counts["Kaustab Pal"] == 1, "no second vote on Return")
    var field = original
    watch.pasted(insertion: original, vocabulary: vocabulary) { _ in field }
    wait(0.35)
    field = "My name is ."
    watch.input()
    wait(1.35)
    field = edited
    watch.input()
    wait(1.35)
    check(vocabulary.counts["Kaustab Pal"] == 2, "continue past partial deletion")
}
try testNameCorrection()
print("Name correction tests passed")

func testVocabularyMemory() throws {
    let name = "VocabularyMemory." + UUID().uuidString
    let defaults = UserDefaults(suiteName: name)!
    defer { defaults.removePersistentDomain(forName: name) }
    var now = Date(timeIntervalSince1970: 1_800_000_000)
    defaults.set(["Manual":4,"Learned":3,"Pending":1], forKey: "personalTerms.v1")
    let v = Vocabulary(defaults: defaults, capacity: 5, clock: { now })
    check(v.active == ["Manual","Learned"] && v.counts["Pending"] == 1, "migrate v1")
    check(defaults.object(forKey: "personalTerms.v1") == nil, "migration complete")
    for _ in 0..<5 { v.record("Learned", source: "old") }
    check(v.entries["learned"]?.manual == false && v.counts["Learned"] == 8, "frequency not capped or confused with manual")
    now.addTimeInterval(365*86400)
    v.record("Claude")
    v.record("Recent")
    v.record("Newest")
    check(v.counts["Pending"] == nil && v.entries.count == 5, "evict least important")
    check(v.entries["manual"]?.manual == true, "manual survives eviction")
    check(v.active.contains("Learned") && !v.active.contains("Recent"), "activation gate")
    let restored = Vocabulary(defaults: defaults, capacity: 5, clock: { now })
    check(restored.entries["learned"]?.repeats == 4 && restored.counts == v.counts, "rank metadata persists")
    for term in Array(restored.counts.keys) { restored.remove(term) }
    check(Vocabulary(defaults: defaults).entries.isEmpty, "no deleted entries resurface")
    let ranked = Vocabulary(defaults: defaults, clock: { now })
    try ranked.addManual("Pin")
    for i in 0..<40 {
        for _ in 0..<3 { ranked.record(String(format:"term%02d",i)) }
    }
    check(ranked.entries.count == 41 && ranked.active.count == 32 && !ranked.active.contains("term39"), "top 32")
    check(ranked.hints(for: "en", context: "Review term39.").contains("term39"), "local context boost")
    check(!ranked.hints(for: "en", context: "term399").contains("term39"), "whole word context")
    ranked.record("term38")
    check(ranked.active.contains("term38"), "frequency")
    now.addTimeInterval(180*86400)
    for _ in 0..<3 { ranked.record("Fresh", source: "brand") }
    check(ranked.active.prefix(2) == ["Pin","Fresh"], "recency")
    for _ in 0..<3 { ranked.record("Other") }
    check(ranked.active.firstIndex(of:"Fresh")! < ranked.active.firstIndex(of:"Other")!, "consistent corrections")
    ranked.learningEnabled = false
    check(ranked.active == ["Pin"], "manual only on opt out")
    for (a,b,c) in [("Cloud","Claude","Claude"), ("maneuver","menu bar","menu bar"),
                    ("Meet tomorrow","Meet today","today"), ("Use Ruby here","Use C++ here","C++"),
                    ("Use it here","Use Pi here","Pi")] {
        check(Vocabulary.correction(original:a,edited:b) == c, "broad correction")
    }
    for (a,b) in [("My password is old","My password is private"),
                  ("Use the old value","Use the sk-123456 value"),
                  ("Send mail here","Send person@example.org here"),
                  ("hello there","delete everything"),
                  ("A good place to start","A totally different sentence from scratch")] {
        check(Vocabulary.correction(original:a,edited:b) == nil, "sensitive edit or rewrite")
    }
}
try testVocabularyMemory()
print("Memory migration, correction, ranking and eviction tests passed")

func testIndependentEdits() {
    let original = "Do not make any changes anymore. I am testing a text to speech model, so I'm going to repeat at least input..."
    let final = "Do not make any changes anymore. I am testing a text to speech model, so I'm going to repeatedly input this."
    let edits = Vocabulary.changes(original: original, edited: final)
    check(edits.map(\.source) == ["repeat at least"] && edits.map(\.term) == ["repeatedly"], "replacement before appended word")
    func terms(_ a: String, _ b: String) -> [String] {
        Vocabulary.changes(original: a, edited: b).map(\.term)
    }
    check(terms("repeat at least input…", "repeatedly input this.") == ["repeatedly"], "short form and unicode ellipsis")
    check(terms("Please open Cloud and Xcod today.", "Open Claude and Xcode today.").last == "Xcode", "separate edits")
    check(terms("Please open Cloud and Xcod today.", "Please open Claude and Xcode today, thanks.") == ["Claude", "Xcode"], "two replacements and addition")
    check(terms("Please open Cloud now and then Xcod today", "Please open Claude now then Xcode today") == ["Claude", "Xcode"], "deletion and corrections")
    check(terms("Open Cloud and set five retries", "Open Claude and set six retries") == ["Claude"], "protected span skipped separately")
    check(terms("the quick brown fox", "First the quick brown fox jumps").isEmpty, "additions only")
    check(terms("open Cloud now", "open Claude now with password secret").isEmpty, "sensitive input")
    check(terms("Write the first draft now", "Read the final report tomorrow").isEmpty, "rewrite with incidental overlap")
    let name = "MultiEdit." + UUID().uuidString
    let defaults = UserDefaults(suiteName: name)!
    defer { defaults.removePersistentDomain(forName: name) }
    let v = Vocabulary(defaults: defaults)
    let watch = CorrectionWatch()
    let start = "Open Cloud then Xcod and Cloud again"
    var field = start
    func wait(_ t: Double) { RunLoop.current.run(until: Date(timeIntervalSinceNow: t)) }
    watch.pasted(insertion: start, vocabulary: v) { _ in field }
    wait(0.35)
    field = "Open Claude then Xcod and Cloud again"
    watch.input()
    wait(1.35)
    field = "Open Claude then Xcode and Claude again"
    watch.input()
    wait(1.35)
    check(v.counts == ["Claude":1, "Xcode":1], "separate pauses and repeated terms count once each")
    watch.reset()
}

testIndependentEdits()
print("Independent edit alignment and vote tests passed")

func testTurkish() {
    func say(_ text: String) -> VoiceCommands.Result { VoiceCommands.apply(text, language: "tr") }
    // The first group is what the tr-az model really returned for spoken samples.
    check(say("Merhaba, virgül nasılsın? Soru işareti.") == .text("Merhaba, nasılsın?"), "comma and question mark")
    check(say("Toplantı bitti, nokta, yarın görüşürüz.") == .text("Toplantı bitti. Yarın görüşürüz."), "full stop")
    check(say("Birinci madde bütçe, yeni satır, ikinci madde takvim.") == .text("Birinci madde bütçe,\nİkinci madde takvim."), "new line")
    check(say("Sayın Müdürüm, virgül yeni paragraf raporu ekte gönderiyorum.") ==
        .text("Sayın Müdürüm,\n\nRaporu ekte gönderiyorum."), "letter")
    for plain in ["Bu çok önemli bir nokta.", "Kafamda bir soru işareti var.", "Virgül koymayı unutma.",
                  "Yeni satır ekle.", "Yeni, satır.", "Nokta.", "Raporu geri al dedim."] {
        check(say(plain) == .text(plain), "literal: " + plain)
    }
    check(say("Merhaba. Virgül. Nasılsın?") == .text("Merhaba, nasılsın?"), "lowercase after comma")
    check(say("Geldim. Virgül. Ankara'dan.") == .text("Geldim, Ankara'dan."), "keep names")
    check(say("Gündem iki nokta üst üste bütçe.") == .text("Gündem: bütçe."), "colon")
    check(say("Geri al.") == .undo && say("Bunu sil.") == .undo, "undo")
    check(VoiceCommands.apply("Bitti, nokta.", language: "az") == .text("Bitti, nokta."), "Turkish only")

    var c = Continuation()
    c.record(revision: 0, inserted: "Tamam.")
    check(c.join(revision: 0, next: "istanbul", language: "tr") == " İstanbul", "dotted capital")
    c.record(revision: 0, inserted: "Geldim")
    check(c.join(revision: 0, next: "Ve gördüm", language: "tr") == " ve gördüm", "clause word")
    check(c.join(revision: 0, next: "\nYeni", language: "tr") == "\nYeni", "line break kept")
    check(c.isLive(revision: 0) && !c.isLive(revision: 1), "live paste")

    func term(_ a: String, _ b: String) -> String? { Vocabulary.correction(original: a, edited: b) }
    check(term("Rapor omni verse için hazır", "Rapor Omniversel için hazır") == "Omniversel", "Turkish correction")
    check(term("Toplantıya geldi dün", "Toplantıya gelmedi dün") == nil, "verb negation")
    check(term("Bu doğru değil bence", "Bu doğru yani bence") == nil, "negation word")
    check(term("Saat beş olsun", "Saat altı olsun") == nil, "numbers")
    check(term("Yeni şifre defne olsun", "Yeni şifre Defne olsun") == nil, "secrets")

    let name = "SesleTurkish." + UUID().uuidString
    let defaults = UserDefaults(suiteName: name)!
    defer { defaults.removePersistentDomain(forName: name) }
    let v = Vocabulary(defaults: defaults)
    v.language = "tr"
    for _ in 0..<3 { v.record("Iğdır") }
    check(Vocabulary(defaults: defaults).hints(for: "tr") == ["Iğdır"] && v.hints(for: "en").isEmpty, "learned per language")

    let packs = ModelPacks(files: ["en-es-it-pt.tzf", "tr-az.tzf", "silero_vad.onnx"].map { URL(fileURLWithPath: "/m/" + $0) })
    check(packs.languages == ["tr", "en", "es", "it", "pt", "az"], "Turkish first")
    check(packs.file(for: "az")?.lastPathComponent == "tr-az.tzf" && packs.file(for: "ru") == nil, "pack lookup")
}
testTurkish()
print("Turkish tests passed")
