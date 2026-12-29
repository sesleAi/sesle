import AVFoundation
import Foundation

/// Records microphone audio and resamples it to 16 kHz mono Float32 for tinyasr.
final class Recorder {
    private let engine = AVAudioEngine()
    private let outFormat = AVAudioFormat(commonFormat: .pcmFormatFloat32,
                                          sampleRate: 16_000,
                                          channels: 1,
                                          interleaved: false)!
    private var converter: AVAudioConverter?
    private let lock = NSLock()
    private var samples: [Float] = []
    private var running = false
    /// Smoothed microphone level, 0...1, for the recording HUD.
    private(set) var level: Float = 0

    static func ensureMicPermission(_ done: @escaping (Bool) -> Void) {
        switch AVCaptureDevice.authorizationStatus(for: .audio) {
        case .authorized:
            done(true)
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .audio) { granted in
                DispatchQueue.main.async { done(granted) }
            }
        default:
            done(false)
        }
    }

    func start() throws {
        guard !running else { return }
        let input = engine.inputNode
        // The engine already records from the system default. Setting the same device again can leave it silent.
        if let device = Microphones.deviceToUse(), device != Microphones.defaultInputID() {
            do {
                try input.auAudioUnit.setDeviceID(device)
                Log.write("recording with microphone device \(device)")
            } catch {
                Log.write("could not select microphone \(device): \(error)")
            }
        }
        let inFormat = input.outputFormat(forBus: 0)
        guard inFormat.sampleRate > 0, let conv = AVAudioConverter(from: inFormat, to: outFormat) else {
            throw NSError(domain: "Sesle", code: 1,
                          userInfo: [NSLocalizedDescriptionKey: "Cannot convert microphone format"])
        }
        // Highest-quality sample-rate conversion down to tinyasr's 16 kHz.
        conv.sampleRateConverterQuality = AVAudioQuality.max.rawValue
        conv.sampleRateConverterAlgorithm = AVSampleRateConverterAlgorithm_Mastering
        converter = conv
        lock.lock()
        samples.removeAll(keepingCapacity: true)
        level = 0
        lock.unlock()
        running = true

        // Smaller tap buffers give the HUD a smoother, more responsive level.
        input.installTap(onBus: 0, bufferSize: 1024, format: inFormat) { [weak self] buffer, _ in
            self?.handle(buffer: buffer, inFormat: inFormat)
        }
        engine.prepare()
        try engine.start()
    }

    private func handle(buffer: AVAudioPCMBuffer, inFormat: AVAudioFormat) {
        guard running, let conv = converter else { return }
        let ratio = 16_000.0 / inFormat.sampleRate
        let outCap = AVAudioFrameCount(Double(buffer.frameLength) * ratio) + 128
        guard let out = AVAudioPCMBuffer(pcmFormat: outFormat, frameCapacity: outCap) else { return }

        var fed = false
        var conversionError: NSError?
        let status = conv.convert(to: out, error: &conversionError) { _, outStatus in
            if fed {
                outStatus.pointee = .noDataNow
                return nil
            }
            fed = true
            outStatus.pointee = .haveData
            return buffer
        }
        if status == .haveData || status == .inputRanDry,
           let ch = out.floatChannelData?[0], out.frameLength > 0 {
            let n = Int(out.frameLength)
            var sum: Float = 0
            for i in 0..<n {
                let x = ch[i]
                sum += x * x
            }
            let rms = sqrt(sum / Float(max(n, 1)))
            let db = 20 * log10(max(rms, 1e-7))
            let normalized = min(1, max(0, (db + 55) / 45))
            lock.lock()
            samples.append(contentsOf: UnsafeBufferPointer(start: ch, count: n))
            level = level * 0.35 + normalized * 0.65
            lock.unlock()
        }
    }

    /// Stops recording and returns the captured audio (16 kHz mono).
    func stop() -> [Float] {
        guard running else { return [] }
        running = false
        engine.inputNode.removeTap(onBus: 0)
        engine.stop()
        converter = nil
        lock.lock()
        let s = samples
        samples.removeAll(keepingCapacity: false)
        lock.unlock()
        return s
    }
}
