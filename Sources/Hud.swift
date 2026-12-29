import AppKit
import Foundation

/// Floating capsule under the menu bar: a bright, symmetric waveform driven
/// by the microphone while recording, pulsing dots while transcribing, and a
/// fade when idle.
final class RecordingHUD {
    enum Mode { case hidden, recording, transcribing }

    private let panel: NSPanel
    private let view: HUDView
    private var mode: Mode = .hidden
    private var timer: Timer?
    /// Recent microphone levels, oldest first; the newest sample is the centre bar.
    private var history: [CGFloat] = Array(repeating: 0, count: 25)
    private var smoothed: CGFloat = 0

    init() {
        let size = NSSize(width: 196, height: 44)
        panel = NSPanel(contentRect: NSRect(origin: .zero, size: size),
                        styleMask: [.borderless, .nonactivatingPanel],
                        backing: .buffered,
                        defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.ignoresMouseEvents = true
        panel.hidesOnDeactivate = false
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle, .stationary]
        view = HUDView(frame: NSRect(origin: .zero, size: size))
        panel.contentView = view
        position()
    }

    private func position() {
        guard let screen = NSScreen.main ?? NSScreen.screens.first else { return }
        let visible = screen.visibleFrame
        let size = panel.frame.size
        // Under the menu bar, centred horizontally.
        let x = visible.midX - size.width / 2
        let y = visible.maxY - size.height - 4
        panel.setFrameOrigin(NSPoint(x: x, y: y))
    }

    /// Feeds the current microphone level (0...1) and mode; call from main thread.
    func update(mode: Mode, level: CGFloat) {
        if mode != .hidden, self.mode == .hidden {
            position()
            panel.alphaValue = 0
            panel.orderFrontRegardless()
        }
        self.mode = mode
        if mode == .recording {
            // Quick attack, gentle release so the waveform feels alive.
            let target = max(0, min(1, level))
            smoothed = target > smoothed ? smoothed + (target - smoothed) * 0.65 : smoothed + (target - smoothed) * 0.28
            history.removeFirst()
            history.append(smoothed)
        }
        view.mode = mode
        view.history = history
        view.phase += 1.0 / 60.0
        view.needsDisplay = true
        if mode == .hidden, panel.alphaValue > 0 {
            NSAnimationContext.runAnimationGroup({ ctx in
                ctx.duration = 0.25
                panel.animator().alphaValue = 0
            }, completionHandler: { [weak self] in
                if self?.mode == .hidden { self?.panel.orderOut(nil) }
            })
        } else if mode != .hidden, panel.alphaValue < 1 {
            NSAnimationContext.runAnimationGroup({ ctx in
                ctx.duration = 0.12
                panel.animator().alphaValue = 1
            })
        }
        ensureTimer()
    }

    private func ensureTimer() {
        guard timer == nil else { return }
        timer = Timer.scheduledTimer(withTimeInterval: 1.0 / 60.0, repeats: true) { [weak self] _ in
            guard let self = self else { return }
            if self.mode == .transcribing {
                self.smoothed = 0
                self.history = Array(repeating: 0, count: self.history.count)
                self.view.mode = .transcribing
                self.view.phase += 1.0 / 60.0
                self.view.needsDisplay = true
            } else if self.mode == .hidden && self.panel.alphaValue == 0 {
                self.timer?.invalidate()
                self.timer = nil
            }
        }
    }

    deinit { timer?.invalidate() }
}

/// Draws the capsule: solid smoked plate, bright symmetric waveform or dots.
final class HUDView: NSView {
    var mode: RecordingHUD.Mode = .hidden { didSet { needsDisplay = true } }
    var history: [CGFloat] = []
    var phase: CGFloat = 0

    override var isOpaque: Bool { false }

    override func draw(_ dirtyRect: NSRect) {
        guard mode != .hidden else { return }
        switch mode {
        case .hidden:
            break
        case .recording:
            drawWaveform(bounds)
        case .transcribing:
            drawDots(bounds)
        }
    }

    /// Symmetric rounded bars radiating from the centre: each pair reads one
    /// recent microphone sample, newest at the middle, so the voice ripples
    /// outward while you speak.
    private func drawWaveform(_ area: NSRect) {
        let count = max(history.count, 1)
        let bars = count % 2 == 0 ? count + 1 : count
        let half = (bars - 1) / 2
        let pitch: CGFloat = 6.6
        let barWidth: CGFloat = 3.4
        let totalWidth = pitch * CGFloat(bars - 1)
        let startX = area.midX - totalWidth / 2
        let maxHeight = area.height - 12

        for i in 0..<bars {
            let distance = abs(i - half)
            let sampleIndex = max(0, min(count - 1, count - 1 - distance))
            let raw = history.isEmpty ? 0 : history[sampleIndex]
            // Compress quiet input upward so normal speech clearly moves the bars.
            let level = pow(max(0, min(1, raw)), 0.55)
            let spatial = max(0.4, 1 - CGFloat(distance) / CGFloat(half + 2) * 0.7)
            // Faint idle motion so the waveform always reads as listening.
            let wobble: CGFloat = 0.12 * spatial * (0.5 + 0.5 * sin(phase * 5.5 + CGFloat(distance) * 0.8))
            let h = max(5, min(maxHeight, (level * spatial + wobble) * maxHeight))
            let x = startX + CGFloat(i) * pitch - barWidth / 2
            let rect = NSRect(x: x, y: area.midY - h / 2, width: barWidth, height: h)

            // Dark soft halo behind each bar: the white waveform stays legible on
            // light and dark windows alike, without any capsule behind it.
            let halo = NSBezierPath(roundedRect: rect.insetBy(dx: -2.2, dy: -2.2),
                                    xRadius: barWidth / 2 + 2.2, yRadius: barWidth / 2 + 2.2)
            NSColor(calibratedWhite: 0.0, alpha: 0.32 + 0.18 * level).setFill()
            halo.fill()

            if level > 0.12 {
                let glow = NSBezierPath(roundedRect: rect.insetBy(dx: -1.0, dy: -1.0),
                                        xRadius: barWidth / 2 + 1.0, yRadius: barWidth / 2 + 1.0)
                NSColor(calibratedWhite: 1.0, alpha: 0.18 + 0.22 * level).setFill()
                glow.fill()
            }

            let bar = NSBezierPath(roundedRect: rect, xRadius: barWidth / 2, yRadius: barWidth / 2)
            NSColor(calibratedWhite: 1.0, alpha: 0.9 + 0.1 * min(1, level * 1.2)).setFill()
            bar.fill()
        }
    }

    /// Three bright staggered dots while the model transcribes (no background).
    private func drawDots(_ area: NSRect) {
        let count = 3
        let pitch: CGFloat = 16
        let startX = area.midX - pitch * CGFloat(count - 1) / 2
        for i in 0..<count {
            let wave = 0.5 + 0.5 * sin(phase * 6.0 - CGFloat(i) * 0.9)
            let r: CGFloat = 3.4 + 1.8 * wave
            let center = NSPoint(x: startX + CGFloat(i) * pitch, y: area.midY)
            let halo = NSBezierPath(ovalIn: NSRect(x: center.x - r - 2.4, y: center.y - r - 2.4,
                                                   width: (r + 2.4) * 2, height: (r + 2.4) * 2))
            NSColor(calibratedWhite: 0.0, alpha: 0.4).setFill()
            halo.fill()
            let dot = NSBezierPath(ovalIn: NSRect(x: center.x - r, y: center.y - r, width: r * 2, height: r * 2))
            NSColor(calibratedWhite: 1.0, alpha: 0.72 + 0.28 * wave).setFill()
            dot.fill()
        }
    }
}
