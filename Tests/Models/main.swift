import Foundation

let suite = "TinyDictateModelTest." + UUID().uuidString
let defaults = UserDefaults(suiteName: suite)!
defer { defaults.removePersistentDomain(forName: suite) }
precondition(SpeechModel.selected(for: "en", defaults: defaults) == .tiny)
SpeechModel.apple.save(for: "en", defaults: defaults)
precondition(SpeechModel.selected(for: "uk", defaults: defaults) == .tiny)
let audio = try Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[1]))
let samples = audio.withUnsafeBytes { Array($0.bindMemory(to: Float.self)) }
let tiny = await SpeechModel.tiny.recognize(samples, language: "en", terms: []) { "tiny" }
precondition(tiny.used == .tiny && tiny.text == "tiny")
if #available(macOS 26, *) {
    precondition(SpeechModel.selected(for: "en", defaults: defaults) == .apple)
    let unavailable = await SpeechModel.apple.recognize(samples, language: "zz", terms: []) { "fallback" }
    precondition(unavailable.used == .tiny && unavailable.text == "fallback")
    if let locale = await AppleSpeech.installed("en") {
        print("Testing Apple Speech", locale.identifier)
        for terms in [[], ["TinyDictate", "ASR"]] {
            let result = await SpeechModel.apple.recognize(samples, language: "en", terms: terms) { "unexpected fallback" }
            print(result.used.rawValue, result.text)
            precondition(result.used == .apple && result.text.lowercased().contains("test"))
        }
    } else { print("Skipped live Apple test because no English asset is installed") }
}
SpeechModel.tiny.save(for: "en", defaults: defaults)
precondition(SpeechModel.selected(for: "en", defaults: defaults) == .tiny)
print("Model selection tests passed")
