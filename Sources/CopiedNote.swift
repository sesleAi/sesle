import AppKit

/// "Kopyalandı · ⌘V" under the menu bar for a moment after a dictation.
final class CopiedNote {
    private var panel: NSPanel?
    private var hide: DispatchWorkItem?

    func show(_ text: String) {
        hide?.cancel()
        panel?.orderOut(nil)
        let label = NSTextField(labelWithString: text)
        label.font = .systemFont(ofSize: 14, weight: .semibold)
        label.textColor = .white
        label.sizeToFit()
        let size = NSSize(width: label.frame.width + 36, height: 36)
        label.setFrameOrigin(NSPoint(x: 18, y: (size.height - label.frame.height) / 2))
        guard let screen = NSScreen.main ?? NSScreen.screens.first else { return }
        let frame = NSRect(x: screen.frame.midX - size.width / 2, y: screen.visibleFrame.maxY - 48,
                           width: size.width, height: size.height)
        let panel = NSPanel(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.ignoresMouseEvents = true
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        let view = NSView(frame: NSRect(origin: .zero, size: size))
        view.wantsLayer = true
        view.layer?.backgroundColor = NSColor(srgbRed: 0.02, green: 0.28, blue: 0.31, alpha: 0.97).cgColor
        view.layer?.cornerRadius = size.height / 2
        view.addSubview(label)
        panel.contentView = view
        panel.orderFrontRegardless()
        self.panel = panel
        let work = DispatchWorkItem { [weak self] in self?.panel?.orderOut(nil) }
        hide = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.5, execute: work)
    }
}
