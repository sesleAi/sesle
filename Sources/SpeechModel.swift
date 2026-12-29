import AVFoundation
import Foundation
import Speech

enum SpeechModel: String, CaseIterable {
    case tiny = "TinyASR"
    case apple = "Apple Speech"

    static func selected(for language: String, defaults: UserDefaults = .standard) -> SpeechModel {
        guard #available(macOS 26, *), defaults.string(forKey: "speechModel.\(language)") == apple.rawValue else { return .tiny }
        return .apple
    }

    func save(for language: String, defaults: UserDefaults = .standard) {
        defaults.set(rawValue, forKey: "speechModel.\(language)")
    }

    // The bundled decoder stays available if macOS evicts a speech asset.
    func recognize(_ samples: [Float], language: String, terms: [String],
                   tiny: () -> String) async -> (text: String, used: SpeechModel) {
        if self == .apple, #available(macOS 26, *) {
            do {
                let text = try await AppleSpeech.transcribe(samples, language: language, terms: terms)
                if !text.isEmpty { return (text, .apple) }
            } catch {
                Log.write("Apple Speech unavailable, retrying locally with TinyASR")
            }
        }
        return (tiny(), .tiny)
    }
}

@available(macOS 26, *)
enum AppleSpeech {
    enum Failure: Error { case missingAsset, conversion }

    static func preferred(_ language: String, in locales: [Locale]) -> Locale? {
        let choices = locales.filter { $0.language.languageCode?.identifier == language }
        return choices.first { $0.region == Locale.current.region }
            ?? choices.first { $0.identifier == "en_US" }
            ?? choices.sorted { $0.identifier < $1.identifier }.first
    }

    static func installed(_ language: String) async -> Locale? {
        guard SpeechTranscriber.isAvailable else { return nil }
        return preferred(language, in: await SpeechTranscriber.installedLocales)
    }

    static func downloadable(_ language: String) async -> Locale? {
        guard SpeechTranscriber.isAvailable else { return nil }
        return preferred(language, in: await SpeechTranscriber.supportedLocales)
    }

    static func install(_ locale: Locale) async throws {
        let module = SpeechTranscriber(locale: locale, preset: .transcription)
        if let request = try await AssetInventory.assetInstallationRequest(supporting: [module]) {
            try await request.downloadAndInstall()
        }
    }

    static func transcribe(_ samples: [Float], language: String, terms: [String]) async throws -> String {
        guard let locale = await installed(language) else { throw Failure.missingAsset }
        let module = SpeechTranscriber(locale: locale, preset: .transcription)
        let analyzer = SpeechAnalyzer(modules: [module])
        if !terms.isEmpty {
            let context = AnalysisContext()
            context.contextualStrings[.general] = terms
            try await analyzer.setContext(context)
        }
        guard let format = await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith: [module]),
              let source = AVAudioFormat(standardFormatWithSampleRate: 16_000, channels: 1),
              let converter = AVAudioConverter(from: source, to: format) else { throw Failure.conversion }
        let input = AsyncStream.makeStream(of: AnalyzerInput.self)
        let reader = Task {
            var text = ""
            for try await result in module.results {
                if result.isFinal {
                    let segment = String(result.text.characters)
                    if text.last?.isWhitespace == false, segment.first?.isLetter == true { text += " " }
                    text += segment
                }
            }
            return text.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        defer { reader.cancel() }
        let feeder = Task {
            defer { input.continuation.finish() }
            for offset in stride(from: 0, to: samples.count, by: 16_000) {
                try Task.checkCancellation()
                let count = min(16_000, samples.count - offset)
                guard let pcm = AVAudioPCMBuffer(pcmFormat: source, frameCapacity: AVAudioFrameCount(count)),
                      let output = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(format.sampleRate) + 256)
                else { throw Failure.conversion }
                pcm.frameLength = AVAudioFrameCount(count)
                samples.withUnsafeBufferPointer { pcm.floatChannelData![0].update(from: $0.baseAddress! + offset, count: count) }
                var supplied = false
                var error: NSError?
                let status = converter.convert(to: output, error: &error) { _, flag in
                    if supplied {
                        flag.pointee = offset + count == samples.count ? .endOfStream : .noDataNow
                        return nil
                    }
                    supplied = true
                    flag.pointee = .haveData
                    return pcm
                }
                guard status != .error else { throw Failure.conversion }
                if output.frameLength > 0 { input.continuation.yield(AnalyzerInput(buffer: output)) }
            }
        }
        defer { feeder.cancel() }
        do {
            _ = try await analyzer.analyzeSequence(input.stream)
            try await feeder.value
            try await analyzer.finalizeAndFinishThroughEndOfInput()
            return try await reader.value
        } catch {
            await analyzer.cancelAndFinishNow()
            throw error
        }
    }
}
