import AppKit
import AVFoundation
import ServiceManagement
import SwiftUI
import Sparkle

final class SetupWindow: NSWindow, NSWindowDelegate {
    private let model = SetupModel()

    // Capture the destination when recording begins. A closed practice session
    // must never fall through to the clipboard or a newly focused application.
    func practiceReceiver() -> ((String) -> Void)? {
        guard isKeyWindow, model.page == 3 else { return nil }
        let session = model.session
        return { [weak self] text in
            guard let self, self.isVisible, self.model.page == 3,
                  self.model.session == session, !text.isEmpty else { return }
            if let last = self.model.sample.last, !last.isWhitespace { self.model.sample += " " }
            self.model.sample += text
        }
    }

    static var needed: Bool { !UserDefaults.standard.bool(forKey: "setupComplete") }

    init(learning: Binding<Bool>, updater: SPUUpdater, agents: [String], configure: @escaping () -> Void) {
        super.init(contentRect: NSRect(x: 0, y: 0, width: 520, height: 430),
                   styleMask: [.titled, .closable, .fullSizeContentView], backing: .buffered, defer: false)
        isReleasedWhenClosed = false
        titlebarAppearsTransparent = true
        titleVisibility = .hidden
        title = "Set Up Tiny Dictate"
        delegate = self
        contentView = NSHostingView(rootView: SetupView(learning: learning, updater: updater,
            agents: agents, configure: configure, finish: { [weak self] in self?.close() }, model: model))
        center()
    }

    func windowWillClose(_ notification: Notification) {
        model.sample = ""
        model.session = UUID()
        // Drop the practice transcript and stop the permission timer after closing.
        DispatchQueue.main.async { [weak self] in self?.contentView = nil }
        UserDefaults.standard.set(true, forKey: "setupComplete")
        UserDefaults.standard.removeObject(forKey: "setupResume")
    }
}

private final class SetupModel: ObservableObject {
    var session = UUID()
    @Published var page = UserDefaults.standard.bool(forKey: "setupResume") ? 1 : 0 {
        didSet { session = UUID() }
    }
    @Published var mic = AVCaptureDevice.authorizationStatus(for: .audio)
    @Published var shortcut = Permissions.granted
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
                heading("Tiny Dictate", "Hold Option (⌥), speak, then release to type.\nYour speech stays on this Mac.")
                TimelineView(.animation(minimumInterval: 1/24, paused: reduceMotion)) { tick in
                    Canvas { ctx, size in
                        let t = tick.date.timeIntervalSinceReferenceDate * 4
                        for x in 0..<35 {
                            let level = 2.0 + 2.0 * sin(t + Double(x) * 0.53)
                            let h = Int(level * sin(Double(x) * Double.pi / 34.0))
                            for y in -h...h {
                                let dot = CGRect(x: x * 7, y: 28 + 7 * y, width: 5, height: 5)
                                ctx.fill(Path(ellipseIn: dot), with: .color(Color(red: 1, green: 0.33 + Double(x)/70, blue: 0.13)))
                            }
                        }
                    }
                }.frame(width: 243, height: 61).padding(.top, 24)
            case 1:
                heading("Allow dictation", "The microphone captures your voice. Shortcut access lets\nTiny Dictate listen for Option and paste your words.")
                VStack(spacing: 4) {
                    Label("Dictation stays on your Mac", systemImage: "lock.fill").font(.headline)
                    Text("Tiny Dictate never uploads your audio, transcripts or vocabulary.")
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
                        else { Button("Open Settings") { Permissions.openSettings() } }
                    }
                }.padding(16).background(.quaternary.opacity(0.45), in: RoundedRectangle(cornerRadius: 14)).padding(.top, 18)
                if !model.shortcut {
                    Text("Enable Tiny Dictate in \(Permissions.listName).").font(.callout).padding(.top, 12)
                    if Permissions.isSplit {
                        Button("Restart after allowing access") {
                            UserDefaults.standard.set(true, forKey: "setupResume")
                            UserDefaults.standard.synchronize()
                            Permissions.restart()
                        }.buttonStyle(.link)
                    }
                }
            case 2:
                heading("Make it yours", "Change these options anytime in the menu bar.")
                VStack(alignment: .leading, spacing: 12) {
                    Toggle("Learn vocabulary from English corrections", isOn: Binding(get: { learning }, set: { learning = $0; model.objectWillChange.send() }))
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
                    Toggle("Automatically check for updates on GitHub", isOn: Binding(
                        get: { updater.automaticallyChecksForUpdates },
                        set: { updater.automaticallyChecksForUpdates = $0; model.objectWillChange.send() }))
                }.toggleStyle(.checkbox).frame(maxWidth: .infinity, alignment: .leading).padding(.top, 22)
            default:
                heading("Try it here", "Hold Option (⌥) and say a few words.\nRelease to see your transcript.")
                TextEditor(text: $model.sample).focused($focused).font(.body).padding(10)
                    .frame(height: 106).background(.background, in: RoundedRectangle(cornerRadius: 10))
                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(.secondary.opacity(0.35)))
                    .padding(.vertical, 18).onAppear { focused = true }
                Text(model.shortcut && model.mic == .authorized ? "Find Tiny Dictate in your menu bar." : "Go back to allow both permissions or finish setup later.")
                    .foregroundStyle(.secondary)
            }
            Spacer()
            HStack {
                Button(model.page == 0 ? "Skip setup" : "Back") { if model.page == 0 { finish() } else { model.page -= 1 } }.buttonStyle(.plain)
                Spacer()
                ForEach(0..<4) { i in Circle().fill(i == model.page ? Color.orange : .secondary.opacity(0.3)).frame(width: 6, height: 6) }
                Spacer()
                Button(model.page == 3 ? "Finish" : "Continue") {
                    if model.page == 3 { finish() } else { model.page += 1 }
                }.buttonStyle(.borderedProminent).controlSize(.large).tint(.orange)
            }
        }.padding(.horizontal, 40).padding(.vertical, 26).frame(width: 520, height: 430)
        .onReceive(Timer.publish(every: 1, on: .main, in: .common).autoconnect()) { _ in
            if model.page == 1 || model.page == 3 {
                model.mic = AVCaptureDevice.authorizationStatus(for: .audio)
                model.shortcut = Permissions.granted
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
