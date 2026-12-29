import AppKit
import Sparkle
import SwiftUI

let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let controller = SPUStandardUpdaterController(startingUpdater: false, updaterDelegate: nil, userDriverDelegate: nil)
let window = SetupWindow(learning: .constant(true), updater: controller.updater, agents: [], configure: {})
app.activate(ignoringOtherApps: true)
window.makeKeyAndOrderFront(nil)

func click(_ x: CGFloat) {
    for type: NSEvent.EventType in [.leftMouseDown, .leftMouseUp] {
        app.postEvent(NSEvent.mouseEvent(with: type, location: NSPoint(x: x, y: 42), modifierFlags: [],
            timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
            context: nil, eventNumber: 1, clickCount: 1, pressure: 1)!, atStart: false)
    }
}

func editor(in view: NSView) -> NSTextView? {
    if let text = view as? NSTextView { return text }
    return view.subviews.compactMap(editor).first
}

func snapshot(_ name: String) {
    let view = window.contentView!
    let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds)!
    view.cacheDisplay(in: view.bounds, to: bitmap)
    try! bitmap.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "build/\(name).png"))
}

var receive: ((String) -> Void)?
let sample = CommandLine.arguments[1]
for step in 0...7 {
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.6 * Double(step + 1)) {
        switch step {
        case 0, 1, 2:
            precondition(window.practiceReceiver() == nil)
            if step == 1 { snapshot("permissions") }
            click(433)
        case 3:
            window.makeFirstResponder(nil)
            receive = window.practiceReceiver()!
            receive!(sample)
        case 4:
            precondition(editor(in: window.contentView!)?.string == sample)
            window.practiceReceiver()!("Again.")
        case 5:
            precondition(editor(in: window.contentView!)?.string == sample + " Again.")
            snapshot("practice")
            click(55)
        case 6:
            precondition(window.practiceReceiver() == nil)
            click(433)
        default:
            receive!("Stale result")
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                precondition(editor(in: window.contentView!)?.string == sample + " Again.")
                window.close()
                print("Practice field, repeated dictation and late result tests passed")
                exit(0)
            }
        }
    }
}
app.run()
