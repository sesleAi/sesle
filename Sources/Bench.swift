import AVFoundation
import Darwin
import Foundation

/// Headless accuracy benchmark: decodes generated (or manifest-supplied)
/// recordings with tinyasr and reports word/character error rates and latency.
private struct BenchmarkCase {
    let label: String
    let reference: String
    let category: String
    let language: String
    let contextTitle: String?
    let contextText: String?
    let samples: [Float]
}

private struct BenchmarkResult {
    let `case`: BenchmarkCase
    let hypothesis: String
    let latency: Double
    let audioSeconds: Double
    let wordEdits: Int
    let wordCount: Int
    let charEdits: Int
    let charCount: Int
}

/// `--bench [manifest.json] [--beam N] [--score S] [--verbose]`
func runBench(_ args: [String]) -> Never {
    var beam: UInt32 = 16
    var score: Float = 0
    let compare = args.contains("--compare")
    var terms: [String] = []
    var verbose = false
    var manifestPath: String?
    var maxVoices = 2
    var i = 2
    while i < args.count {
        let arg = args[i]
        switch arg {
        case "--term":
            guard i + 1 < args.count else { fputs("--term requires a phrase\n", stderr); exit(1) }
            i += 1
            terms.append(args[i])
        case "--beam":
            if i + 1 < args.count, let value = UInt32(args[i + 1]) { beam = value; i += 1 }
        case "--score":
            if i + 1 < args.count, let value = Float(args[i + 1]) { score = value; i += 1 }
        case "--voices":
            if i + 1 < args.count, let value = Int(args[i + 1]) { maxVoices = max(1, value); i += 1 }
        case "--verbose", "-v":
            verbose = true
        default:
            if manifestPath == nil && !arg.hasPrefix("-") { manifestPath = arg }
        }
        i += 1
    }

    let executable = URL(fileURLWithPath: CommandLine.arguments[0])
    let modelDir = executable.deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("Resources/models")
    let threads = UInt32(max(1, min(4, ProcessInfo.processInfo.activeProcessorCount)))
    guard let pack = ModelPacks(directory: modelDir).file(for: "en") else {
        fputs("benchmark: no English model in the bundle\n", stderr)
        exit(1)
    }
    let transcriber = Transcriber(modelPath: pack.path,
                                  vadPath: modelDir.appendingPathComponent("silero_vad.onnx").path,
                                  paraPath: modelDir.appendingPathComponent("tinypar.tpar").path,
                                  threads: threads, beam: beam)
    let languages = transcriber.languages
    guard languages.contains("en") else {
        fputs("benchmark: the bundled model has no English language (\(languages))\n", stderr)
        exit(1)
    }

    var tempDir: URL?
    let cases: [BenchmarkCase]
    if let manifestPath = manifestPath {
        do {
            cases = try loadManifest(URL(fileURLWithPath: manifestPath))
        } catch {
            fputs("benchmark: could not load manifest: \(error)\n", stderr)
            exit(1)
        }
    } else {
        do {
            let dir = FileManager.default.temporaryDirectory
                .appendingPathComponent("sesle-bench-\(getpid())")
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            tempDir = dir
            cases = try generateSyntheticCases(in: dir, maxVoices: maxVoices)
        } catch {
            if let dir = tempDir { try? FileManager.default.removeItem(at: dir) }
            fputs("benchmark: could not generate synthetic corpus: \(error)\n", stderr)
            exit(1)
        }
    }

    guard !cases.isEmpty else {
        if let dir = tempDir { try? FileManager.default.removeItem(at: dir) }
        fputs("benchmark: no cases\n", stderr)
        exit(1)
    }

    print("Sesle accuracy benchmark")
    print("cases: \(cases.count)  beam: \(beam)  context score: \(score > 0 ? String(format: "%.2f", score) : "default")")
    print("")
    for hints in (compare && !terms.isEmpty ? [[], terms] : [terms]) {
        print("\nEngine: tiny, vocabulary entries: \(hints.count)")
        runCases(cases, transcriber: transcriber, score: score, terms: hints, verbose: verbose)
        fflush(stdout)
    }
    if let dir = tempDir { try? FileManager.default.removeItem(at: dir) }
    exit(0)
}

private func runCases(_ cases: [BenchmarkCase], transcriber: Transcriber,
                      score: Float, terms: [String], verbose: Bool) {
    if verbose {
        print(pad("case", 28) + " " + pad("WER", 8, right: true) + " " + pad("CER", 8, right: true) + " " + pad("ms", 8, right: true) + "  transcript")
    }

    var results: [BenchmarkResult] = []
    results.reserveCapacity(cases.count)
    for item in cases {
        let started = ProcessInfo.processInfo.systemUptime
        let hypothesis = transcriber.transcribe(item.samples, lang: item.language, contextTitle: item.contextTitle,
                                                 contextText: item.contextText, contextScore: score,
                                                 vocabulary: terms) ?? ""
        let latency = ProcessInfo.processInfo.systemUptime - started
        let refWords = benchmarkWords(item.reference, language: item.language)
        let hypWords = benchmarkWords(hypothesis, language: item.language)
        let wordEdits = editDistance(refWords, hypWords)
        let refChars = Array(normalizeCharacters(item.reference, language: item.language))
        let hypChars = Array(normalizeCharacters(hypothesis, language: item.language))
        let charEdits = editDistance(refChars, hypChars)
        let result = BenchmarkResult(case: item,
                                     hypothesis: hypothesis,
                                     latency: latency,
                                     audioSeconds: Double(item.samples.count) / 16_000.0,
                                     wordEdits: wordEdits,
                                     wordCount: max(refWords.count, 1),
                                     charEdits: charEdits,
                                     charCount: max(refChars.count, 1))
        results.append(result)
        if verbose {
            let wer = Double(wordEdits) / Double(max(refWords.count, 1)) * 100
            let cer = Double(charEdits) / Double(max(refChars.count, 1)) * 100
            print(pad(item.label, 28) + " "
                  + pad(String(format: "%.1f%%", wer), 8, right: true) + " "
                  + pad(String(format: "%.1f%%", cer), 8, right: true) + " "
                  + pad(String(format: "%.0f", latency * 1000), 8, right: true) + "  "
                  + hypothesis)
        }
    }

    printSummary(results)
    let times = results.map(\.latency).sorted()
    let duration = times.reduce(0, +)
    let audio = results.map(\.audioSeconds).reduce(0, +)
    func percentile(_ p: Double) -> Double { times[Int(ceil(p * Double(times.count))) - 1] * 1000 }
    print(String(format: "Audio %.2fs, processing %.2fs, p50 %.1f ms, p95 %.1f ms, %.2fx realtime, %.2f clips/s",
                 audio, duration, percentile(0.50), percentile(0.95), audio / duration, Double(times.count) / duration))
}

private func printSummary(_ results: [BenchmarkResult]) {
    var categories: [String] = []
    for result in results where !categories.contains(result.case.category) {
        categories.append(result.case.category)
    }
    print(pad("category", 14) + " "
          + pad("cases", 6, right: true) + " "
          + pad("WER", 8, right: true) + " "
          + pad("CER", 8, right: true) + " "
          + pad("ser%", 8, right: true) + " "
          + pad("avg ms", 8, right: true) + " "
          + pad("RTF", 9, right: true))

    func line(_ name: String, _ subset: [BenchmarkResult]) {
        let refWords = subset.reduce(0) { $0 + $1.wordCount }
        let edits = subset.reduce(0) { $0 + $1.wordEdits }
        let refChars = subset.reduce(0) { $0 + $1.charCount }
        let charEdits = subset.reduce(0) { $0 + $1.charEdits }
        let sentenceErrors = subset.filter { $0.wordEdits > 0 }.count
        let totalLatency = subset.reduce(0.0) { $0 + $1.latency }
        let totalAudio = subset.reduce(0.0) { $0 + $1.audioSeconds }
        let wer = refWords > 0 ? Double(edits) / Double(refWords) * 100 : 0
        let cer = refChars > 0 ? Double(charEdits) / Double(refChars) * 100 : 0
        let ser = subset.isEmpty ? 0 : Double(sentenceErrors) / Double(subset.count) * 100
        let avgMs = subset.isEmpty ? 0 : totalLatency / Double(subset.count) * 1000
        let rtf = totalAudio > 0 ? totalLatency / totalAudio : 0
        print(pad(name, 14) + " "
              + pad(String(subset.count), 6, right: true) + " "
              + pad(String(format: "%.2f%%", wer), 8, right: true) + " "
              + pad(String(format: "%.2f%%", cer), 8, right: true) + " "
              + pad(String(format: "%.1f%%", ser), 8, right: true) + " "
              + pad(String(format: "%.0f", avgMs), 8, right: true) + " "
              + pad(String(format: "%.3f", rtf), 9, right: true))
    }

    for category in categories {
        line(category, results.filter { $0.case.category == category })
    }
    print("")
    line("OVERALL", results)

    let errors = results.filter { $0.wordEdits > 0 }
    if !errors.isEmpty {
        print("")
        print("Mismatches (up to 12):")
        for result in errors.prefix(12) {
            print("  [\(result.case.label)]")
            print("    ref: \(result.case.reference)")
            print("    got: \(result.hypothesis)")
        }
    }
}

private func pad(_ text: String, _ width: Int, right: Bool = false) -> String {
    let count = text.count
    if count >= width { return String(text.prefix(width)) }
    let spaces = String(repeating: " ", count: width - count)
    return right ? spaces + text : text + spaces
}

// MARK: - Synthetic corpus

private func generateSyntheticCases(in dir: URL, maxVoices: Int) throws -> [BenchmarkCase] {
    let voices = pickVoices(limit: maxVoices)
    guard !voices.isEmpty else {
        throw NSError(domain: "Bench", code: 1,
                      userInfo: [NSLocalizedDescriptionKey: "no English say voices found"])
    }
    let sentences: [(String, String)] = [
        ("proper-name-1", "Sesle turns speech into text on your Mac."),
        ("proper-name-2", "Omniversel is building tools for engineers."),
        ("technical", "We shipped the new SwiftUI interface for Xcode yesterday."),
        ("notch", "Ship it before the notch blocks the menu bar."),
        ("general-1", "Please review the pull request and merge it after the tests pass."),
        ("numbers", "Set a reminder for tomorrow at nine thirty in the morning."),
        ("pangram", "The quick brown fox jumps over the lazy dog."),
        ("general-2", "I need to fix the microphone permission and restart the app."),
        ("short-1", "Cool."),
        ("short-2", "Okay."),
    ]

    var cases: [BenchmarkCase] = []
    var fileIndex = 0
    for voice in voices {
        for (label, sentence) in sentences {
            let url = dir.appendingPathComponent("case-\(fileIndex).wav")
            fileIndex += 1
            try runSay(voice: voice, text: sentence, output: url)
            let clean = try loadAudio(url)
            let base = "\(label) [\(voice)]"
            cases.append(BenchmarkCase(label: base, reference: sentence, category: "clean",
                                        language: "en", contextTitle: nil, contextText: nil,
                                        samples: clean))
            cases.append(BenchmarkCase(label: base + " quiet", reference: sentence, category: "quiet",
                                        language: "en", contextTitle: nil, contextText: nil,
                                        samples: scale(clean, 0.08)))
            cases.append(BenchmarkCase(label: base + " noise", reference: sentence, category: "noise",
                                        language: "en", contextTitle: nil, contextText: nil,
                                        samples: addNoise(clean, snrDB: 12, seed: UInt64(fileIndex))))
            cases.append(BenchmarkCase(label: base + " truncated", reference: sentence, category: "truncated",
                                        language: "en", contextTitle: nil, contextText: nil,
                                        samples: truncateSpeech(clean, by: 1600)))
        }
    }
    return cases
}

private func pickVoices(limit: Int) -> [String] {
    let task = Process()
    task.executableURL = URL(fileURLWithPath: "/usr/bin/say")
    task.arguments = ["-v", "?"]
    let pipe = Pipe()
    task.standardOutput = pipe
    try? task.run()
    let data = pipe.fileHandleForReading.readDataToEndOfFile()
    task.waitUntilExit()
    let output = String(data: data, encoding: .utf8) ?? ""

    let novelty: Set<String> = [
        "Bad News", "Bahh", "Bells", "Boing", "Bubbles", "Cellos", "Wobble", "Jester",
        "Organ", "Superstar", "Trinoids", "Whisper", "Zarvox", "Albert", "Fred", "Junior",
        "Ralph", "Kathy", "Grandma", "Grandpa", "Good News", "Hysterical", "Flo", "Eddy",
        "Reed", "Rocko", "Sandy", "Shelley", "Sandy", "Eddy",
    ]
    struct Candidate { let full: String; let base: String; let locale: String }
    var candidates: [Candidate] = []
    let regex = try? NSRegularExpression(pattern: "^(.*?)\\s+([a-z]{2}_[A-Z]{2})\\s+#")
    var seen = Set<String>()
    for line in output.split(separator: "\n") {
        let text = String(line)
        guard let match = regex?.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) else { continue }
        guard let nameRange = Range(match.range(at: 1), in: text),
              let localeRange = Range(match.range(at: 2), in: text) else { continue }
        let full = String(text[nameRange]).trimmingCharacters(in: .whitespaces)
        let locale = String(text[localeRange])
        guard locale.hasPrefix("en_") else { continue }
        var base = full
        if let paren = base.firstIndex(of: "(") {
            base = String(base[..<paren]).trimmingCharacters(in: .whitespaces)
        }
        if novelty.contains(base) { continue }
        guard seen.insert(full).inserted else { continue }
        candidates.append(Candidate(full: full, base: base, locale: locale))
    }

    var chosen: [String] = []
    let preferredUS = ["Samantha", "Alex", "Ava", "Zoe", "Evan", "Tom", "Karen", "Moira", "Tessa"]
    if let voice = preferredUS.lazy.compactMap({ base in
        candidates.first(where: { $0.locale == "en_US" && $0.base == base })?.full
    }).first {
        chosen.append(voice)
    } else if let first = candidates.filter({ $0.locale == "en_US" }).sorted(by: { $0.base < $1.base }).first {
        chosen.append(first.full)
    }
    let preferredIN = ["Aman", "Rishi", "Veena", "Isha", "Neerja"]
    if let voice = preferredIN.lazy.compactMap({ base in
        candidates.first(where: { $0.locale == "en_IN" && $0.base == base })?.full
    }).first {
        chosen.append(voice)
    } else if let first = candidates.filter({ $0.locale == "en_IN" }).sorted(by: { $0.base < $1.base }).first {
        chosen.append(first.full)
    }
    for candidate in candidates.sorted(by: { ($0.locale, $0.base) < ($1.locale, $1.base) })
    where chosen.count < limit && !chosen.contains(candidate.full) {
        chosen.append(candidate.full)
    }
    return Array(chosen.prefix(limit))
}

/// Removes trailing silence, then cuts `by` samples of actual speech from the
/// end — simulating a dictation stopped slightly too early.
private func truncateSpeech(_ samples: [Float], by cut: Int) -> [Float] {
    var end = samples.count
    while end > 0 && abs(samples[end - 1]) < 0.01 { end -= 1 }
    // Keep a short natural decay after the last loud sample.
    end = min(samples.count, end + 400)
    return Array(samples[0..<max(0, end - cut)])
}

private func runSay(voice: String, text: String, output: URL) throws {
    let task = Process()
    task.executableURL = URL(fileURLWithPath: "/usr/bin/say")
    task.arguments = ["-v", voice, "--file-format=WAVE", "--data-format=LEF32@16000", "-o", output.path, text]
    try task.run()
    task.waitUntilExit()
    guard task.terminationStatus == 0 else {
        throw NSError(domain: "Bench", code: Int(task.terminationStatus),
                      userInfo: [NSLocalizedDescriptionKey: "say failed for \(voice)"])
    }
}

// MARK: - Manifest

private func loadManifest(_ url: URL) throws -> [BenchmarkCase] {
    let data = try Data(contentsOf: url)
    guard let entries = try JSONSerialization.jsonObject(with: data) as? [[String: Any]] else {
        throw NSError(domain: "Bench", code: 2,
                      userInfo: [NSLocalizedDescriptionKey: "manifest must be a JSON array of objects"])
    }
    let base = url.deletingLastPathComponent()
    var cases: [BenchmarkCase] = []
    for (index, entry) in entries.enumerated() {
        guard let audio = entry["audio"] as? String,
              let reference = entry["reference"] as? String else {
            throw NSError(domain: "Bench", code: 3,
                          userInfo: [NSLocalizedDescriptionKey: "entry \(index) needs audio and reference"])
        }
        let audioURL = audio.hasPrefix("/") ? URL(fileURLWithPath: audio) : base.appendingPathComponent(audio)
        let samples = try loadAudio(audioURL)
        cases.append(BenchmarkCase(label: entry["id"] as? String ?? "case-\(index)",
                                   reference: reference,
                                   category: entry["category"] as? String ?? "custom",
                                   language: entry["language"] as? String ?? "en",
                                   contextTitle: entry["contextTitle"] as? String,
                                   contextText: entry["contextText"] as? String,
                                   samples: samples))
    }
    return cases
}

// MARK: - Audio

private func loadAudio(_ url: URL) throws -> [Float] {
    let file = try AVAudioFile(forReading: url)
    let inFormat = file.processingFormat
    let frameCount = AVAudioFrameCount(file.length)
    guard let buffer = AVAudioPCMBuffer(pcmFormat: inFormat, frameCapacity: frameCount) else {
        throw NSError(domain: "Bench", code: 4,
                      userInfo: [NSLocalizedDescriptionKey: "cannot allocate audio buffer"])
    }
    try file.read(into: buffer)
    if inFormat.commonFormat == .pcmFormatFloat32, inFormat.sampleRate == 16_000,
       inFormat.channelCount == 1, let channel = buffer.floatChannelData?[0] {
        return Array(UnsafeBufferPointer(start: channel, count: Int(buffer.frameLength)))
    }
    let outFormat = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: 16_000,
                                  channels: 1, interleaved: false)!
    guard let converter = AVAudioConverter(from: inFormat, to: outFormat) else {
        throw NSError(domain: "Bench", code: 5,
                      userInfo: [NSLocalizedDescriptionKey: "cannot convert \(url.lastPathComponent)"])
    }
    converter.sampleRateConverterQuality = AVAudioQuality.max.rawValue
    converter.sampleRateConverterAlgorithm = AVSampleRateConverterAlgorithm_Mastering
    let ratio = 16_000.0 / inFormat.sampleRate
    let outCapacity = AVAudioFrameCount(Double(buffer.frameLength) * ratio) + 256
    guard let out = AVAudioPCMBuffer(pcmFormat: outFormat, frameCapacity: outCapacity) else {
        throw NSError(domain: "Bench", code: 6,
                      userInfo: [NSLocalizedDescriptionKey: "cannot allocate output buffer"])
    }
    var supplied = false
    var output: [Float] = []
    while true {
        out.frameLength = 0
        var conversionError: NSError?
        let status = converter.convert(to: out, error: &conversionError) { _, outStatus in
            if supplied {
                outStatus.pointee = .endOfStream
                return nil
            }
            supplied = true
            outStatus.pointee = .haveData
            return buffer
        }
        if let channel = out.floatChannelData?[0], out.frameLength > 0 {
            output.append(contentsOf: UnsafeBufferPointer(start: channel, count: Int(out.frameLength)))
        }
        if status == .endOfStream || status == .error { break }
    }
    return output
}

private func scale(_ samples: [Float], _ gain: Float) -> [Float] {
    samples.map { $0 * gain }
}

/// Deterministic white noise scaled to the given SNR relative to the speech.
private func addNoise(_ samples: [Float], snrDB: Double, seed: UInt64) -> [Float] {
    guard !samples.isEmpty else { return samples }
    var sumSquares: Double = 0
    for sample in samples { sumSquares += Double(sample) * Double(sample) }
    let signalRMS = sqrt(sumSquares / Double(samples.count))
    guard signalRMS > 0 else { return samples }
    let noiseRMS = signalRMS / pow(10, snrDB / 20)
    var state = seed &* 6364136223846793005 &+ 1442695040888963407
    func nextUniform() -> Double {
        state = state &* 6364136223846793005 &+ 1442695040888963407
        return Double((state >> 33) & 0x7FFF_FFFF) / Double(0x7FFF_FFFF)
    }
    var out = samples
    for index in out.indices {
        // Sum of uniforms approximates Gaussian noise, deterministic for the seed.
        let gaussian = (nextUniform() + nextUniform() + nextUniform() + nextUniform() - 2.0) * 1.732
        out[index] += Float(gaussian * noiseRMS)
    }
    return out
}

// MARK: - Metrics

private func normalizeCharacters(_ text: String, language: String) -> String {
    benchmarkWords(text, language: language).joined()
}

// MARK: - Number normalization

private enum NumberSpelling {
    static func formatter(for language: String) -> NumberFormatter {
        let f = NumberFormatter()
        switch language {
        case "ru": f.locale = Locale(identifier: "ru_RU")
        case "uk": f.locale = Locale(identifier: "uk_UA")
        default: f.locale = Locale(identifier: "en_US")
        }
        f.numberStyle = .spellOut
        return f
    }

    static func words(_ value: NSDecimalNumber, language: String) -> String {
        formatter(for: language).string(from: value) ?? value.stringValue
    }

    static func ordinal(_ value: Int, language: String) -> String {
        guard language == "en" else { return words(NSDecimalNumber(value: value), language: language) }
        let parts = words(NSDecimalNumber(value: value), language: language).split(whereSeparator: { $0 == " " || $0 == "-" }).map(String.init)
        guard var last = parts.last else { return String(value) }
        let irregular: [String: String] = [
            "one": "first", "two": "second", "three": "third", "four": "fourth",
            "five": "fifth", "six": "sixth", "seven": "seventh", "eight": "eighth",
            "nine": "ninth", "ten": "tenth", "eleven": "eleventh", "twelve": "twelfth"
        ]
        if let replacement = irregular[last] {
            last = replacement
        } else if last.hasSuffix("y") {
            last = String(last.dropLast()) + "ieth"
        } else {
            last += "th"
        }
        return (Array(parts.dropLast()) + [last]).joined(separator: " ")
    }
}

private func replacePattern(_ text: String, pattern: String, with template: String) -> String {
    guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return text }
    return regex.stringByReplacingMatches(in: text, options: [], range: NSRange(text.startIndex..., in: text), withTemplate: template)
}

private func replaceMatches(_ text: String, pattern: String, _ transform: ([String?]) -> String) -> String {
    guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return text }
    let matches = regex.matches(in: text, range: NSRange(text.startIndex..., in: text))
    guard !matches.isEmpty else { return text }
    var output = ""
    var cursor = text.startIndex
    for match in matches {
        guard let range = Range(match.range, in: text) else { continue }
        output += text[cursor..<range.lowerBound]
        let groups = (0..<match.numberOfRanges).map { index -> String? in
            let r = match.range(at: index)
            guard r.location != NSNotFound, let sr = Range(r, in: text) else { return nil }
            return String(text[sr])
        }
        output += transform(groups)
        cursor = range.upperBound
    }
    output += text[cursor...]
    return output
}

private func expandNumbers(_ text: String, language: String) -> String {
    var s = text
    s = replaceMatches(s, pattern: #"\b(\d{1,2}):(\d{2})(?!\d)(?:\s*([ap])\.?\s*m\.?)?"#) { g in
        guard let hs = g[1], let ms = g[2], let hour = Int(hs), let minute = Int(ms),
              (0...23).contains(hour), (0...59).contains(minute) else { return g[0] ?? "" }
        let h = hour % 12 == 0 ? 12 : hour % 12
        var out = NumberSpelling.words(NSDecimalNumber(value: h), language: language)
        if minute == 0 {
            out += " o'clock"
        } else if minute < 10 {
            out += " oh " + NumberSpelling.words(NSDecimalNumber(value: minute), language: language)
        } else {
            out += " " + NumberSpelling.words(NSDecimalNumber(value: minute), language: language)
        }
        if let marker = g[3]?.lowercased(), !marker.isEmpty { out += " " + marker + "m" }
        return out
    }
    s = replacePattern(s, pattern: #"\bin the morning\b"#, with: " am")
    s = replacePattern(s, pattern: #"\bin the afternoon\b"#, with: " pm")
    s = replacePattern(s, pattern: #"\bin the evening\b"#, with: " pm")
    s = replaceMatches(s, pattern: #"(?<![\w.])(\d+(?:,\d{3})*(?:\.\d+)?)\s*%"#) { g in
        let raw = g[1]?.replacingOccurrences(of: ",", with: "") ?? "0"
        return NumberSpelling.words(NSDecimalNumber(string: raw), language: language) + " percent"
    }
    s = replaceMatches(s, pattern: #"\$(\d+(?:,\d{3})*)(?:\.(\d{1,2}))?"#) { g in
        let wholeRaw = g[1]?.replacingOccurrences(of: ",", with: "") ?? "0"
        let whole = NSDecimalNumber(string: wholeRaw)
        var out = NumberSpelling.words(whole, language: language) + (whole == 1 ? " dollar" : " dollars")
        if let centsRaw = g[2], let cents = Int(centsRaw.padding(toLength: 2, withPad: "0", startingAt: 0)), cents > 0 {
            out += " " + NumberSpelling.words(NSDecimalNumber(value: cents), language: language) + (cents == 1 ? " cent" : " cents")
        }
        return out
    }
    s = replaceMatches(s, pattern: #"\b(\d+)(st|nd|rd|th)\b"#) { g in
        guard let raw = g[1], let value = Int(raw) else { return g[0] ?? "" }
        return NumberSpelling.ordinal(value, language: language)
    }
    s = replaceMatches(s, pattern: #"(?<![\w.])\d+(?:,\d{3})*(?:\.\d+)?(?![\w])"#) { g in
        let raw = g[0]?.replacingOccurrences(of: ",", with: "") ?? ""
        guard !raw.isEmpty else { return "" }
        return NumberSpelling.words(NSDecimalNumber(string: raw), language: language)
    }
    s = replacePattern(s, pattern: #"\b(hundred|thousand|million|billion|trillion)\s+and\b"#, with: "$1")
    return s
}

private func benchmarkWords(_ text: String, language: String) -> [String] {
    let expanded = expandNumbers(text, language: language)
    let lowered = expanded.lowercased()
    var cleaned = ""
    for scalar in lowered.unicodeScalars {
        if CharacterSet.alphanumerics.contains(scalar) || scalar == "'" {
            cleaned.unicodeScalars.append(scalar)
        } else {
            cleaned.append(" ")
        }
    }
    return cleaned.split(whereSeparator: { $0 == " " }).map(String.init)
        .filter { $0 != "o'clock" && $0 != "oclock" }
}
