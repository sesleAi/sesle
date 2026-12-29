import Foundation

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
    check(term("Open Xcod", "Open Xcode") == nil, "missing anchors")
    check(term("Set this to four", "Set this to tour") == nil, "quantity")
    check(term("I never agree", "I lever agree") == nil, "negation")
    check(term(a, b) == "menu bar", "word boundary correction")
    check(term("Improve the influence latency", "Improve the inference latency") == "inference", "similar word")
    check(term("Change the maneuver icon.", "Change the background icon.") == nil, "unrelated substitution")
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
    check(vocabulary.counts["TinyDictate"] == 1, "only one observation per paste")
    watch.input()
    wait(1.35)
    check(vocabulary.counts["TinyDictate"] == 1, "cannot count one paste twice")
    paste() // initial field no longer matches the insertion
    watch.input()
    wait(1.35)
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
    check(vocabulary.counts.count == 32, "cap")
}

testVocabulary()
print("Vocabulary tests passed")
