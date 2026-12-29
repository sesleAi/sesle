import AppKit
import AVFoundation
import ServiceManagement
import SwiftUI
import Sparkle

final class SetupWindow: NSWindow, NSWindowDelegate {
    private let model: SetupModel

    func showPermissions() { model.page = 1 }

    func openShortcutSettings() {
        showPermissions()
        model.openShortcutSettings()
    }

    func activated(_ app: NSRunningApplication) {
        guard isVisible, model.page == 1 else { return }
        if app.bundleIdentifier == "com.apple.systempreferences" {
            model.settingsActivated()
        } else if app.processIdentifier == getpid() || app.activationPolicy == .regular {
            // Closing Settings often activates Finder instead of this menu-bar app.
            if model.returnedFromSettings(), !isKeyWindow {
                NSApp.activate(ignoringOtherApps: true)
                makeKeyAndOrderFront(nil)
            }
        }
    }

    // Capture the destination when recording begins. A closed practice session
    // must never fall through to the clipboard or a newly focused application.
    func practiceReceiver() -> ((String) -> Void)? {
        guard isKeyWindow, model.page == 3, model.ready else { return nil }
        let session = model.session
        return { [weak self] text in
            guard let self, self.isVisible, self.model.page == 3,
                  self.model.session == session, !text.isEmpty else { return }
            if let last = self.model.sample.last, !last.isWhitespace { self.model.sample += " " }
            self.model.sample += text
        }
    }

    /// Updates stay off until this app has a feed of its own.
    static let updatesConfigured = Bundle.main.object(forInfoDictionaryKey: "SUFeedURL") != nil

    static var needed: Bool {
        !UserDefaults.standard.bool(forKey: "setupComplete") || UserDefaults.standard.object(forKey: "setupResume") != nil
    }

    init(learning: Binding<Bool>, updater: SPUUpdater, agents: [String], model: SetupModel, configure: @escaping () -> Void) {
        self.model = model
        super.init(contentRect: NSRect(x: 0, y: 0, width: 520, height: 430),
                   styleMask: [.titled, .closable, .fullSizeContentView], backing: .buffered, defer: false)
        isReleasedWhenClosed = false
        titlebarAppearsTransparent = true
        titleVisibility = .hidden
        title = "Set Up Sesle"
        delegate = self
        contentView = NSHostingView(rootView: SetupView(learning: learning, updater: updater,
            agents: agents, configure: configure, finish: { [weak self] in self?.close() }, model: model))
        center()
    }

    func windowWillClose(_ notification: Notification) {
        model.stopChecking()
        model.sample = ""
        model.session = UUID()
        // Drop the practice transcript and stop the permission timer after closing.
        DispatchQueue.main.async { [weak self] in self?.contentView = nil }
        UserDefaults.standard.set(true, forKey: "setupComplete")
        UserDefaults.standard.removeObject(forKey: "setupResume")
    }
}

final class SetupModel: ObservableObject {
    private let listenerActive: () -> Bool
    private let microphone: () -> AVAuthorizationStatus
    private let needsRestart: Bool
    private let canRestart: () -> Bool
    private let checkPermission: (@escaping (Bool) -> Void) -> Void
    private var advanceWhenReady = false
    private var checkUntil = Date.distantPast
    private var nextCheck = Date.distantPast
    private var checking = false
    private var waitingForSettings = false
    private var visitedSettings = false
    @Published var awaitingApproval = false
    @Published var shortcut = false
    @Published var mic: AVAuthorizationStatus = .notDetermined

    init(listenerActive: @escaping () -> Bool, canRestart: @escaping () -> Bool = { true },
         checkPermission: @escaping (@escaping (Bool) -> Void) -> Void = Permissions.checkAfterChange,
         needsRestart: Bool = Permissions.isSplit,
         microphone: @escaping () -> AVAuthorizationStatus = { AVCaptureDevice.authorizationStatus(for: .audio) }) {
        self.listenerActive = listenerActive
        self.canRestart = canRestart
        self.checkPermission = checkPermission
        self.microphone = microphone
        self.needsRestart = needsRestart
        let defaults = UserDefaults.standard
        let saved = defaults.integer(forKey: "setupResume")
        page = (0...3).contains(saved) ? saved : 1
        advanceWhenReady = page == 1
        defaults.removeObject(forKey: "setupResume")
        refresh()
    }

    var ready: Bool { shortcut && mic == .authorized }
    var canFinishLater: Bool { page == 1 && !ready }
    func refresh() {
        let currentMic = microphone()
        if currentMic != mic {
            mic = currentMic
            if mic == .authorized { checkUntil = Date().addingTimeInterval(60) }
        }
        let active = listenerActive()
        if active != shortcut { shortcut = active }
        if shortcut && awaitingApproval { stopChecking() }
        guard page == 1 else { return }
        if ready && advanceWhenReady {
            advanceWhenReady = false
            page = 2
            return
        }
        guard awaitingApproval, mic == .authorized, canRestart(), !checking else { return }
        if Date() >= checkUntil {
            stopChecking()
            return
        }
        guard Date() >= nextCheck else { return }
        checking = true
        nextCheck = Date().addingTimeInterval(2)
        let token = session
        checkPermission { [weak self] allowed in
            guard let self else { return }
            self.checking = false
            guard allowed, self.session == token, self.page == 1, self.awaitingApproval,
                  self.microphone() == .authorized, self.canRestart(), !self.listenerActive() else { return }
            self.restart()
        }
    }

    func stopChecking() {
        waitingForSettings = false
        visitedSettings = false
        awaitingApproval = false
        checkUntil = .distantPast
    }

    func openShortcutSettings(open: () -> Void = Permissions.openSettings) {
        advanceWhenReady = true
        checkUntil = Date().addingTimeInterval(60)
        waitingForSettings = needsRestart && !shortcut
        visitedSettings = false
        awaitingApproval = waitingForSettings
        open()
    }

    func settingsActivated() {
        if waitingForSettings { visitedSettings = true }
    }

    func returnedFromSettings() -> Bool {
        guard visitedSettings else { return false }
        waitingForSettings = false
        visitedSettings = false
        checkUntil = Date().addingTimeInterval(60)
        refresh()
        return awaitingApproval
    }

    private func restart() {
        stopChecking()
        let defaults = UserDefaults.standard
        defaults.set(page, forKey: "setupResume")
        defaults.synchronize()
        Permissions.restart()
    }

    var session = UUID()
    @Published var page = 0 {
        didSet { session = UUID() }
    }
    @Published var login = SMAppService.mainApp.status
    @Published var problem = ""
    @Published var sample = ""
}

private struct SetupView: View {
    @Binding var learning: Bool
    let updater: SPUUpdater
    let agents: [String]
    let configure: () -> Void
    let finish: () -> Void
    @ObservedObject var model: SetupModel
    @FocusState private var focused: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 0) {
            Spacer()
            switch model.page {
            case 0:
                Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 94, height: 94)
                heading("Sesle", "Hold Option (⌥), speak, then release to type.\nYour speech stays on this Mac.")
                TimelineView(.animation(minimumInterval: 1/24, paused: reduceMotion)) { tick in
                    Canvas { ctx, size in
                        let t = tick.date.timeIntervalSinceReferenceDate * 4
                        for x in 0..<35 {
                            let level = 2.0 + 2.0 * sin(t + Double(x) * 0.53)
                            let h = Int(level * sin(Double(x) * Double.pi / 34.0))
                            for y in -h...h {
                                let dot = CGRect(x: x * 7, y: 28 + 7 * y, width: 5, height: 5)
                                ctx.fill(Path(ellipseIn: dot), with: .color(Color(red: 0.05, green: 0.55 + Double(x)/110, blue: 0.62 + Double(x)/140)))
                            }
                        }
                    }
                }.frame(width: 243, height: 61).padding(.top, 24)
            case 1:
                heading("Allow dictation", "The microphone captures your voice. Shortcut access lets\nSesle listen for Option and paste your words.")
                VStack(spacing: 4) {
                    Label("Dictation stays on your Mac", systemImage: "lock.fill").font(.headline)
                    Text("Sesle never uploads your audio, transcripts or vocabulary.")
                        .font(.callout).foregroundStyle(.secondary).multilineTextAlignment(.center)
                }.padding(.top, 14)
                VStack(spacing: 14) {
                    HStack {
                        Label("Microphone", systemImage: "mic")
                        Spacer()
                        if model.mic == .authorized { granted }
                        else {
                            Button(model.mic == .notDetermined ? "Allow" : "Open Settings") {
                                if model.mic == .notDetermined { AVCaptureDevice.requestAccess(for: .audio) { _ in } }
                                else { NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension?Privacy_Microphone")!) }
                            }
                        }
                    }
                    Divider()
                    HStack {
                        Label("Shortcut and paste", systemImage: "keyboard")
                        Spacer()
                        if model.shortcut { granted }
                        else { Button("Open Settings") { model.openShortcutSettings() } }
                    }
                }.padding(16).background(.quaternary.opacity(0.45), in: RoundedRectangle(cornerRadius: 14)).padding(.top, 18)
                if model.awaitingApproval {
                    Text("Enable Sesle in \(Permissions.listName).\nSesle restarts automatically after approval.").multilineTextAlignment(.center).padding(.top, 12)
                } else if !model.shortcut {
                    Text("Enable Sesle in \(Permissions.listName).").font(.callout).padding(.top, 12)
                }
            case 2:
                heading("Make it yours", "Change these options anytime in the menu bar.")
                VStack(alignment: .leading, spacing: 12) {
                    Toggle("Learn vocabulary from my corrections", isOn: Binding(get: { learning }, set: { learning = $0; model.objectWillChange.send() }))
                    if learning {
                        Text("Saved locally. Standard text fields require Accessibility access.").font(.caption).foregroundStyle(.secondary)
                        if !agents.isEmpty {
                            Button("Choose agent hooks…", action: configure)
                            Text(agents.joined(separator: " · ")).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    Toggle("Launch at login", isOn: Binding(get: { model.login == .enabled || model.login == .requiresApproval }, set: changeLogin))
                    if model.login == .requiresApproval {
                        Button("Approve in Login Items") { SMAppService.openSystemSettingsLoginItems() }
                    }
                    if !model.problem.isEmpty { Text(model.problem).font(.caption).foregroundStyle(.red) }
                    if SetupWindow.updatesConfigured {
                        Toggle("Automatically check for updates on GitHub", isOn: Binding(
                            get: { updater.automaticallyChecksForUpdates },
                            set: { updater.automaticallyChecksForUpdates = $0; model.objectWillChange.send() }))
                    }
                }.toggleStyle(.checkbox).frame(maxWidth: .infinity, alignment: .leading).padding(.top, 22)
            default:
                if model.ready {
                    heading("Try it here", "Hold Option (⌥) and say a few words.\nRelease to see your transcript.")
                    TextEditor(text: $model.sample).focused($focused).font(.body).padding(10)
                        .frame(height: 106).background(.background, in: RoundedRectangle(cornerRadius: 10))
                        .overlay(RoundedRectangle(cornerRadius: 10).stroke(.secondary.opacity(0.35)))
                        .padding(.vertical, 18).onAppear { focused = true }
                    Text("Find Sesle in your menu bar.").foregroundStyle(.secondary)
                } else {
                    heading("Finish setting up dictation", "The microphone and Option shortcut must both be ready before you can try dictation.")
                    Button("Review Permissions") { model.page = 1 }.padding(.top, 18)
                }
            }
            Spacer()
            HStack {
                Button(model.page == 0 ? "Skip setup" : model.canFinishLater ? "Finish later" : "Back") {
                    if model.page == 0 || model.canFinishLater { finish() }
                    else { model.page -= 1 }
                }.buttonStyle(.plain)
                Spacer()
                ForEach(0..<4) { i in Circle().fill(i == model.page ? Color.teal : .secondary.opacity(0.3)).frame(width: 6, height: 6) }
                Spacer()
                Button(model.page == 3 ? "Finish" : "Continue") {
                    if model.page == 3 { finish() }
                    else { model.page += 1 }
                }.buttonStyle(.borderedProminent).controlSize(.large).tint(.teal)
                    .disabled(model.canFinishLater)
            }
        }.padding(.horizontal, 40).padding(.vertical, 26).frame(width: 520, height: 430)
        .onReceive(Timer.publish(every: 1, on: .main, in: .common).autoconnect()) { _ in
            if model.page == 1 || model.page == 3 {
                model.refresh()
            }
            if model.page == 2 { model.login = SMAppService.mainApp.status }
        }
    }

    private var granted: some View { Label("Allowed", systemImage: "checkmark.circle.fill").foregroundStyle(.green) }

    private func heading(_ title: String, _ detail: String) -> some View {
        VStack(spacing: 10) {
            Text(title).font(.system(size: 28, weight: .bold))
            Text(detail).foregroundStyle(.secondary).multilineTextAlignment(.center).lineSpacing(3)
        }
    }

    private func changeLogin(_ enabled: Bool) {
        model.problem = ""
        do {
            if enabled { try SMAppService.mainApp.register() }
            else { try SMAppService.mainApp.unregister() }
        } catch { model.problem = error.localizedDescription }
        model.login = SMAppService.mainApp.status
    }
}
