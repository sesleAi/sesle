import AppKit
import Sparkle
import SwiftUI

if CommandLine.arguments.dropFirst() == ["--preflight-shortcut"] { exit(0) }
let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let controller = SPUStandardUpdaterController(startingUpdater: false, updaterDelegate: nil, userDriverDelegate: nil)
// The test app has a separate identifier. Exercise an actual restart without
// requesting, granting or revoking any macOS permissions on the host.
let defaults = UserDefaults.standard
let folder = Bundle.main.bundleURL.deletingLastPathComponent()
let resuming = defaults.bool(forKey: "testingRestart")
if !resuming {
    defaults.set(true, forKey: "setupComplete")
    defaults.removeObject(forKey: "setupResume")
    precondition(!SetupWindow.needed)
} else {
    precondition(SetupWindow.needed)
}
var active = false
var micAllowed = resuming
var reportGrant: ((Bool) -> Void)?
let model = SetupModel(listenerActive: { active }, checkPermission: { reportGrant = $0 },
                       needsRestart: true, microphone: { micAllowed ? .authorized : .denied })
let window = SetupWindow(learning: .constant(true), updater: controller.updater, agents: [], model: model, configure: {})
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
    try! bitmap.representation(using: .png, properties: [:])!.write(to: folder.deletingLastPathComponent().appendingPathComponent("\(name).png"))
}

if !resuming {
    let live = SetupModel(listenerActive: { active }, needsRestart: false, microphone: { .authorized })
    live.openShortcutSettings(open: {})
    live.settingsActivated()
    precondition(!live.returnedFromSettings() && !live.awaitingApproval)
    active = true
    live.refresh()
    precondition(live.ready)
    active = false
    window.showPermissions()
    precondition(!model.ready && model.canFinishLater)
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) {
        click(433) // Continue must be disabled.
    }
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.9) {
        precondition(model.page == 1)
        model.openShortcutSettings(open: {})
        precondition(!model.returnedFromSettings())
        model.settingsActivated()
        precondition(model.returnedFromSettings() && !model.returnedFromSettings())
        precondition(model.awaitingApproval && model.canFinishLater)
        precondition(reportGrant == nil)
        micAllowed = true
        model.refresh()
        precondition(reportGrant != nil)
        click(433) // The disabled Continue button must never restart the app.
        defaults.set(true, forKey: "testingRestart")
    }
    DispatchQueue.main.asyncAfter(deadline: .now() + 1.4) {
        snapshot("restart")
        Permissions.checkAfterChange { allowed in
            precondition(allowed)
            reportGrant!(allowed) // No click. Confirmation should trigger a real relaunch.
        }
    }
    DispatchQueue.main.asyncAfter(deadline: .now() + 5) { exit(2) }
    app.run()
    exit(3)
}

precondition(model.page == 1 && !model.ready && !model.awaitingApproval)
precondition(!SetupWindow.needed)
active = false
model.refresh()
precondition(!model.ready && !model.awaitingApproval && model.canFinishLater)
active = true
model.refresh()
precondition(model.page == 2 && model.ready)
let sample = try! String(contentsOf: folder.appendingPathComponent("sample"), encoding: .utf8)
var receive: ((String) -> Void)?
for step in 2...7 {
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.6 * Double(step + 1)) {
        let trace = "Step \(step) page \(model.page) ready \(model.ready) key \(window.isKeyWindow) text \(model.sample.count) editor \(editor(in: window.contentView!)?.string.count ?? -1)\n"
        try! trace.write(to: folder.appendingPathComponent("step-\(step)"), atomically: true, encoding: .utf8)
        if !window.isKeyWindow {
            app.activate(ignoringOtherApps: true)
            window.makeKeyAndOrderFront(nil)
        }
        switch step {
        case 2:
            precondition(window.practiceReceiver() == nil)
            snapshot("resumed")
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
                defaults.removePersistentDomain(forName: Bundle.main.bundleIdentifier!)
                try! "ok".write(to: folder.appendingPathComponent("passed"), atomically: true, encoding: .utf8)
                exit(0)
            }
        }
    }
}
app.run()
