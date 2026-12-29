import AppKit
import Foundation

/// Click-through recording indicator under the menu bar.
final class RecordingHUD {
    enum Mode { case hidden, recording, transcribing }

    private let panel: NSPanel
    private let view: HUDView
    private var mode: Mode = .hidden
    private var timer: Timer?

    var dotted: Bool {
        get { view.dotted }
        set {
            view.dotted = newValue
            UserDefaults.standard.set(newValue, forKey: "dottedWaveform")
            view.needsDisplay = true
        }
    }

    init() {
        let size = NSSize(width: 52, height: 28)
        panel = NSPanel(contentRect: NSRect(origin: .zero, size: size),
                        styleMask: [.borderless, .nonactivatingPanel],
                        backing: .buffered,
                        defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.ignoresMouseEvents = true
        panel.hidesOnDeactivate = false
        panel.level = NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue + 1)
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle, .stationary]
        view = HUDView(frame: NSRect(origin: .zero, size: size))
        view.dotted = UserDefaults.standard.object(forKey: "dottedWaveform") as? Bool ?? true
        panel.contentView = view
        position()
    }

    private func position() {
        guard let screen = NSScreen.main ?? NSScreen.screens.first else { return }
        if screen.safeAreaInsets.top >= 24,
           let left = screen.auxiliaryTopLeftArea, let right = screen.auxiliaryTopRightArea,
           right.minX > left.maxX, right.width >= 42 {
            // Overlap the housing's rounded corner. Only the 42 points to
            // its right contain visible content, entirely within the menu bar.
            view.attached = true
            panel.setFrame(NSRect(x: right.minX - 14, y: right.minY,
                                  width: 56, height: right.height), display: false)
        } else {
            view.attached = false
            panel.setFrame(NSRect(x: screen.frame.midX - 26, y: screen.visibleFrame.maxY - 32,
                                  width: 52, height: 28), display: false)
        }
    }

    /// Feeds the current microphone level (0...1) and mode; call from main thread.
    func update(mode: Mode, level: CGFloat) {
        let previous = self.mode
        self.mode = mode
        if mode != previous {
            timer?.invalidate()
            timer = nil
            if mode == .hidden {
                // Keep the last frame visible through the fade.
                NSAnimationContext.runAnimationGroup({ context in
                    context.duration = 0.16
                    self.panel.animator().alphaValue = 0
                }, completionHandler: { [weak self] in
                    if self?.mode == .hidden { self?.panel.orderOut(nil) }
                })
                return
            }
            if previous == .hidden {
                position()
                panel.alphaValue = 0
                panel.orderFrontRegardless()
                NSAnimationContext.runAnimationGroup { context in
                    context.duration = 0.12
                    self.panel.animator().alphaValue = 1
                }
            }
            view.reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
            if mode == .recording { view.wave = VoiceWave() }
            if mode == .transcribing {
                let timer = Timer(timeInterval: 1.0 / 60, repeats: true) { [weak self] _ in
                    self?.view.advance(transcribing: true, level: 0)
                }
                RunLoop.main.add(timer, forMode: .common)
                self.timer = timer
            }
        }
        if mode != .hidden { view.advance(transcribing: mode == .transcribing, level: level) }
    }

    deinit { timer?.invalidate() }
}

/// A short history of voice energy. Sample by elapsed time so the wave moves
/// at the same speed even when the main run loop misses a frame.
struct VoiceWave {
    static let count = 7
    private var samples = [CGFloat](repeating: 0, count: count)
    private var lastTime: TimeInterval?
    private var fraction: CGFloat = 0
    private(set) var energy: CGFloat = 0
    private(set) var processing: CGFloat = 0

    mutating func advance(to time: TimeInterval, transcribing: Bool, level: CGFloat) {
        let dt = max(0, time - (lastTime ?? time - 1.0 / 60))
        lastTime = time
        if transcribing {
            processing += dt
            return
        }
        // Suppress room tone, with a fast attack and a softer decay.
        let target = min(1, max(0, (level - 0.10) / 0.78))
        energy += (target - energy) * (1 - exp(-dt / (target > energy ? 0.022 : 0.065)))
        fraction += dt / 0.026
        let steps = min(samples.count, Int(fraction))
        fraction -= floor(fraction)
        if steps > 0 {
            samples.removeFirst(steps)
            samples.append(contentsOf: repeatElement(energy, count: steps))
        }
    }

    func amplitude(at index: Int) -> CGFloat {
        let next = index == Self.count - 1 ? energy : samples[index + 1]
        return samples[index] * (1 - fraction) + next * fraction
    }
}

final class HUDView: NSView {
    var wave = VoiceWave()
    var reduceMotion = false
    var attached = false
    var dotted = true
    // The middle responds first. Short, unequal delays on either side
    // let each syllable travel outwards without a synthetic oscillation.
    private let delays = [5, 3, 1, 0, 2, 4, 6]
    private let peaks: [CGFloat] = [7, 12, 16, 20, 14, 17, 8]
    private let colors = (0..<VoiceWave.count).map { i in
        NSColor(srgbRed: 1, green: 0.39 + CGFloat(i) * 0.069, blue: 0.22, alpha: 1)
    }

    func advance(transcribing: Bool, level: CGFloat) {
        wave.advance(to: ProcessInfo.processInfo.systemUptime, transcribing: transcribing, level: level)
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        NSColor.black.setFill()
        if attached {
            // Continue the flat bottom edge and round only the new outer corner.
            var rect = bounds
            rect.origin.x -= 14
            rect.size.width += 14
            rect.size.height += 12
            NSBezierPath(roundedRect: rect, xRadius: 12, yRadius: 12).fill()
        } else {
            NSBezierPath(roundedRect: bounds, xRadius: 14, yRadius: 14).fill()
        }

        let center = attached ? bounds.maxX - 23 : bounds.midX
        let t = min(1, wave.processing / 0.16)
        let blend = reduceMotion && wave.processing > 0 ? 1 : t * t * (3 - 2 * t)
        for i in 0..<VoiceWave.count {
            let offset = CGFloat(i - 3)
            let isDot = i % 2 == 1
            if blend == 1 && !isDot { continue }
            let amplitude = reduceMotion ? wave.energy : wave.amplitude(at: VoiceWave.count - 1 - delays[i])
            let pulse = reduceMotion ? 1 : 0.5 + 0.5 * cos(wave.processing * 8 - offset * 0.85)
            let width: CGFloat = 2.5 + (isDot ? blend * (0.5 + pulse) : 0)
            let height = width + (1 - blend) * amplitude * (peaks[i] - 2.5)
            let x = center + offset * 4
            let rect = NSRect(x: x - width / 2, y: bounds.midY - height / 2, width: width, height: height)
            let alpha = isDot ? 1 - blend * 0.6 * (1 - pulse) : 1 - blend
            colors[i].withAlphaComponent(alpha).setFill()
            if dotted {
                drawColumn(x: x, width: width, extent: (height - width) / 2, color: colors[i], alpha: alpha)
            } else {
                NSBezierPath(roundedRect: rect, xRadius: width / 2, yRadius: width / 2).fill()
            }
        }
    }

    // Keep one steady dot per column. Grow the next pair continuously as
    // the original waveform crosses each row, without rounding the audio.
    private func drawColumn(x: CGFloat, width: CGFloat, extent: CGFloat, color: NSColor, alpha: CGFloat) {
        let mid = bounds.midY
        NSBezierPath(ovalIn: NSRect(x: x - width / 2, y: mid - width / 2, width: width, height: width)).fill()
        let pitch: CGFloat = 3
        for row in 1...3 {
            let amount = min(1, extent / pitch - CGFloat(row - 1))
            if amount <= 0 { break }
            let radius = 0.75 + 0.45 * amount
            let offset = CGFloat(row) * pitch
            color.withAlphaComponent(alpha * amount).setFill()
            for y in [mid - offset, mid + offset] {
                NSBezierPath(ovalIn: NSRect(x: x - radius, y: y - radius,
                                            width: 2 * radius, height: 2 * radius)).fill()
            }
        }
    }
}
