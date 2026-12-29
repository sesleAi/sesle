import AppKit
import Foundation

/// Floating capsule under the menu bar: an audio-reactive bar field while
/// recording, pulsing dots while transcribing, fades out when idle.
final class RecordingHUD {
    enum Mode { case hidden, recording, transcribing }

    private let panel: NSPanel
    private let view: HUDView
    private var mode: Mode = .hidden
    private var timer: Timer?
    private var levels: [CGFloat] = Array(repeating: 0, count: 11)
    private var smoothed: CGFloat = 0

    init() {
        let size = NSSize(width: 132, height: 44)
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
        let y = visible.maxY - size.height - 6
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
            smoothed = max(level, smoothed * 0.72)
            levels.removeFirst()
            levels.append(smoothed)
        }
        view.mode = mode
        view.levels = levels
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
                self.levels = Array(repeating: 0, count: self.levels.count)
                self.view.mode = .transcribing
                self.view.phase += 1.0 / 60.0
                self.view.needsDisplay = true
            } else if self.mode == .recording {
                // Recorder pushes levels through update(); decay between pushes.
            } else if self.mode == .hidden && self.panel.alphaValue == 0 {
                self.timer?.invalidate()
                self.timer = nil
            }
        }
    }

    deinit { timer?.invalidate() }
}

/// Draws the capsule: dark plate, hairline rim, and either a bar field or dots.
final class HUDView: NSView {
    var mode: RecordingHUD.Mode = .hidden { didSet { needsDisplay = true } }
    var levels: [CGFloat] = []
    var phase: CGFloat = 0

    override var isOpaque: Bool { false }

    override func draw(_ dirtyRect: NSRect) {
        guard mode != .hidden else { return }
        let inset: CGFloat = 2
        let plate = bounds.insetBy(dx: inset, dy: inset)
        let radius = plate.height / 2

        // Body: smoked glass over whatever is behind, with a soft light rim.
        let body = NSBezierPath(roundedRect: plate, xRadius: radius, yRadius: radius)
        NSColor(calibratedWhite: 0.08, alpha: 0.86).setFill()
        body.fill()
        NSColor(calibratedWhite: 1.0, alpha: 0.14).setStroke()
        body.lineWidth = 1
        body.stroke()
        let topGlow = NSBezierPath()
        topGlow.move(to: NSPoint(x: plate.minX + radius, y: plate.maxY - 1))
        topGlow.line(to: NSPoint(x: plate.maxX - radius, y: plate.maxY - 1))
        NSColor(calibratedWhite: 1.0, alpha: 0.22).setStroke()
        topGlow.lineWidth = 1
        topGlow.stroke()

        switch mode {
        case .hidden:
            break
        case .recording:
            drawBars(plate)
        case .transcribing:
            drawDots(plate)
        }
    }

    /// Vertical rounded bars, tallest at the centre: the voice's recent
    /// level travels out from the middle.
    private func drawBars(_ plate: NSRect) {
        let count = max(levels.count, 1)
        let pitch: CGFloat = 8
        let totalWidth = pitch * CGFloat(count - 1)
        let startX = plate.midX - totalWidth / 2
        let maxHeight = plate.height - 14

        for i in 0..<count {
            let distance = abs(CGFloat(i) - CGFloat(count - 1) / 2) / (CGFloat(count - 1) / 2)
            let envelope = max(0.25, 1 - distance * 0.8)
            let level = i < levels.count ? levels[i] : 0
            // A faint idle wobble so the capsule always reads as "listening".
            let wobble = 0.12 * envelope * (0.5 + 0.5 * sin(phase * 4.5 + CGFloat(i) * 0.7))
            let h = max(4, min(maxHeight, (level * 0.85 + wobble) * maxHeight))
            let rect = NSRect(x: startX + CGFloat(i) * pitch - 1.5,
                              y: plate.midY - h / 2,
                              width: 3,
                              height: h)
            let bar = NSBezierPath(roundedRect: rect, xRadius: 1.5, yRadius: 1.5)
            // Brighter at the centre, dimmer at the edges.
            NSColor(calibratedWhite: 1.0, alpha: 0.35 + 0.6 * (1 - distance) * min(1, 0.25 + level * 1.4)).setFill()
            bar.fill()
        }
    }

    /// Three staggered dots while the model transcribes.
    private func drawDots(_ plate: NSRect) {
        let count = 3
        let pitch: CGFloat = 14
        let startX = plate.midX - pitch * CGFloat(count - 1) / 2
        for i in 0..<count {
            let wave = 0.5 + 0.5 * sin(phase * 6.0 - CGFloat(i) * 0.9)
            let r: CGFloat = 2.5 + 1.5 * wave
            let rect = NSRect(x: startX + CGFloat(i) * pitch - r, y: plate.midY - r, width: r * 2, height: r * 2)
            NSColor(calibratedWhite: 1.0, alpha: 0.35 + 0.55 * wave).setFill()
            NSBezierPath(ovalIn: rect).fill()
        }
    }
}
