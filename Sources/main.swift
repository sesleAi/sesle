import AppKit
import CoreAudio
import Darwin
import Foundation

/// Menu-bar dictation app: hold Option (⌥), speak, release. Text is pasted at the cursor.
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var statusItem: NSStatusItem!
    private var monitor: HotkeyMonitor!
    private let recorder = Recorder()
    private let vocabulary = Vocabulary()
    private let watch = CorrectionWatch()
    private let termsMenu = NSMenu()
    private var learn: Bool { UserDefaults.standard.bool(forKey: "learnCorrections") }
    private let hud = RecordingHUD()
    private let sounds = Sounds()
    private var hudTimer: Timer?
    private var transcriber: Transcriber?
    private var warnedAboutPaste = false
    private var continuation = Continuation()
    private var inputRevision = 0

    private var state: State = .idle
    private var hotkeyActive = false
    private var lang: String = "en"
    private var lastTranscript: String?
    private var languageMenu: NSMenu!
    private var microphoneMenu: NSMenu!
    private var toggleItem: NSMenuItem!
    private var permissionItem: NSMenuItem!
    private var restartItem: NSMenuItem!
    private var lastItem: NSMenuItem!

    private enum State { case idle, recording, transcribing, needsPermission, noModel }

    private var modelDir: URL {
        Bundle.main.resourceURL!.appendingPathComponent("models")
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        Log.write("launch granted=\(Permissions.granted) split=\(Permissions.isSplit) list=\(Permissions.listName)")
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        buildMenu()
        setTitle("T")
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main
        ) { [weak self] note in
            guard let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication else { return }
            if app.processIdentifier != getpid() {
                self?.watch.reset()
                self?.noteUserInput()
            }
        }

        if CommandLine.arguments.contains("--hudtest") {
            runHudTest()
            return
        }

        // Load the model off the main thread so the icon appears immediately.
        let dir = modelDir
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let threads = Self.performanceCores()
            let envBeam = UInt32(ProcessInfo.processInfo.environment["TINYDICTATE_BEAM"] ?? "")
            let t = Transcriber(modelPath: dir.appendingPathComponent("model.tzf").path,
                                vadPath: dir.appendingPathComponent("silero_vad.onnx").path,
                                paraPath: dir.appendingPathComponent("tinypar.tpar").path,
                                threads: threads, beam: envBeam ?? 16)
            let langs = t.languages
            DispatchQueue.main.async { [weak self] in
                guard let self = self else { return }
                Log.write("model loaded langs=\(langs)")
                guard !langs.isEmpty else {
                    self.state = .noModel
                    self.setTitle("T?")
                    return
                }
                self.transcriber = t
                if UserDefaults.standard.string(forKey: "lang") == nil {
                    self.lang = langs.contains("en") ? "en" : langs[0]
                } else {
                    self.lang = UserDefaults.standard.string(forKey: "lang")!
                }
                if !langs.contains(self.lang) { self.lang = langs.contains("en") ? "en" : langs[0] }
                self.populateLanguages(langs)
                self.startHotkey()
            }
        }
    }

    private func runHudTest() {
        let sounds = Sounds()
        sounds.play("start")
        let timer = Timer(timeInterval: 1.0 / 60.0, repeats: true) { [weak self] _ in
            guard let self = self else { return }
            let t = Date().timeIntervalSince1970
            let level = CGFloat(0.35 + 0.4 * abs(sin(t * 5.0)) + 0.15 * abs(sin(t * 13.0)))
            self.hud.update(mode: .recording, level: level)
        }
        RunLoop.main.add(timer, forMode: .common)
        DispatchQueue.main.asyncAfter(deadline: .now() + 4.0) {
            timer.invalidate()
            sounds.play("stop")
            self.hud.update(mode: .transcribing, level: 0)
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
                self.hud.update(mode: .hidden, level: 0)
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { exit(0) }
            }
        }
    }

    private static func performanceCores() -> UInt32 {
        var count: Int32 = 0
        var size = MemoryLayout<Int32>.size
        if sysctlbyname("hw.perflevel0.physicalcpu", &count, &size, nil, 0) == 0, count > 0 {
            return UInt32(count)
        }
        return UInt32(max(1, ProcessInfo.processInfo.activeProcessorCount))
    }

    private func buildMenu() {
        let menu = NSMenu()
        menu.delegate = self
        let header = NSMenuItem(title: "Tiny Dictate", action: nil, keyEquivalent: "")
        header.isEnabled = false
        menu.addItem(header)
        toggleItem = NSMenuItem(title: "Start Dictation", action: #selector(toggleDictation), keyEquivalent: "")
        toggleItem.target = self
        toggleItem.isEnabled = false
        menu.addItem(toggleItem)
        permissionItem = NSMenuItem(title: "Permission: Needed", action: #selector(openPermissionSettings), keyEquivalent: "")
        permissionItem.target = self
        menu.addItem(permissionItem)
        restartItem = NSMenuItem(title: "Restart Tiny Dictate", action: #selector(restartApp), keyEquivalent: "")
        restartItem.target = self
        menu.addItem(restartItem)
        menu.addItem(.separator())
        languageMenu = NSMenu()
        let langItem = NSMenuItem(title: "Language", action: nil, keyEquivalent: "")
        langItem.submenu = languageMenu
        menu.addItem(langItem)
        microphoneMenu = NSMenu()
        let micItem = NSMenuItem(title: "Microphone", action: nil, keyEquivalent: "")
        micItem.submenu = microphoneMenu
        menu.addItem(micItem)
        let learning = menu.addItem(withTitle: "Learn from Corrections", action: #selector(toggleLearning(_:)), keyEquivalent: "")
        learning.target = self
        learning.state = learn ? .on : .off
        learning.toolTip = "Watch edits to English dictations for 20 seconds and store candidate terms locally. Requires Accessibility."
        let terms = menu.addItem(withTitle: "Personal Vocabulary", action: nil, keyEquivalent: "")
        terms.submenu = termsMenu
        lastItem = NSMenuItem(title: "Copy Last Transcript", action: #selector(copyLast), keyEquivalent: "")
        lastItem.target = self
        lastItem.isEnabled = false
        menu.addItem(lastItem)
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "Quit Tiny Dictate", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
        statusItem.menu = menu
    }

    func menuWillOpen(_ menu: NSMenu) {
        updateMenuState()
        termsMenu.removeAllItems()
        if learn && !CaretSpacing.canRead {
            termsMenu.addItem(withTitle: "Learning needs Accessibility access", action: nil, keyEquivalent: "")
        }
        if vocabulary.counts.isEmpty {
            termsMenu.addItem(withTitle: "No corrections yet", action: nil, keyEquivalent: "")
        } else {
            termsMenu.addItem(withTitle: "Select a term to forget it", action: nil, keyEquivalent: "")
            for (term, count) in vocabulary.counts.sorted(by: { $0.key < $1.key }) {
                let title = count >= 3 ? term : "\(term) (\(count)/3)"
                let item = termsMenu.addItem(withTitle: title, action: #selector(forget(_:)), keyEquivalent: "")
                item.target = self
                item.representedObject = term
            }
        }
    }

    @objc private func toggleLearning(_ sender: NSMenuItem) {
        watch.reset()
        UserDefaults.standard.set(!learn, forKey: "learnCorrections")
        sender.state = learn ? .on : .off
    }

    @objc private func forget(_ sender: NSMenuItem) {
        watch.reset()
        if let term = sender.representedObject as? String { vocabulary.remove(term) }
    }

    private func updateMenuState() {
        toggleItem.title = (state == .recording) ? "Stop Dictation" : "Start Dictation"
        toggleItem.isEnabled = (transcriber != nil) && (state == .idle || state == .recording || state == .needsPermission)
        lastItem.isEnabled = lastTranscript != nil
        rebuildMicrophoneMenu()
        if Permissions.granted {
            permissionItem.title = "Permission: Granted"
            permissionItem.isEnabled = false
        } else {
            permissionItem.title = "Allow TinyDictate in \(Permissions.listName)…"
            permissionItem.isEnabled = true
        }
        restartItem.isHidden = !(Permissions.isSplit && !Permissions.granted)
    }

    @objc private func openPermissionSettings() {
        Permissions.openSettings()
    }

    @objc private func restartApp() {
        Log.write("restarting")
        Permissions.restart()
    }

    private func showPermissionInstructions() {
        let a = NSAlert()
        a.messageText = "Allow Tiny Dictate"
        if Permissions.isSplit {
            a.informativeText = """
            Tiny Dictate needs macOS's permission to watch the Option key and paste (post ⌘V). macOS 27.3 keeps both under System Settings › Privacy & Security › \(Permissions.listName), and shows a broad consent screen listing things the override could allow — Tiny Dictate only uses it for key events.

            1. Click Allow System & App Protection Override on that screen (or add TinyDictate in \(Permissions.listName) with +).
            2. Choose Restart Tiny Dictate — macOS only reads the new grant at launch.

            Without the permission you can still dictate with ⌃⌥Space: the transcript is copied to the clipboard so you press ⌘V yourself.
            """
        } else {
            a.informativeText = """
            Allow Tiny Dictate in System Settings › Privacy & Security › \(Permissions.listName) so it can watch the Option key and paste text.
            """
        }
        a.addButton(withTitle: "Open System Settings")
        a.addButton(withTitle: Permissions.isSplit ? "Restart Now" : "Later")
        a.addButton(withTitle: "Later")
        let response = a.runModal()
        if response == .alertFirstButtonReturn {
            Permissions.openSettings()
        } else if response == .alertSecondButtonReturn, Permissions.isSplit {
            Permissions.restart()
        }
    }

    private func setState(_ newState: State) {
        state = newState
        updateMenuState()
    }

    @objc private func toggleDictation() {
        if state == .recording {
            finishDictation()
        } else {
            startDictation()
        }
    }

    private func populateLanguages(_ langs: [String]) {
        languageMenu.removeAllItems()
        for code in langs {
            let item = NSMenuItem(title: code, action: #selector(selectLanguage(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = code
            item.state = (code == lang) ? .on : .off
            languageMenu.addItem(item)
        }
    }

    @objc private func selectLanguage(_ sender: NSMenuItem) {
        guard let code = sender.representedObject as? String else { return }
        lang = code
        UserDefaults.standard.set(code, forKey: "lang")
        for item in languageMenu.items { item.state = (item.representedObject as? String == code) ? .on : .off }
    }

    private func rebuildMicrophoneMenu() {
        microphoneMenu.removeAllItems()
        let automatic = NSMenuItem(title: "Automatic (built-in over Bluetooth)", action: #selector(selectMicrophone(_:)), keyEquivalent: "")
        automatic.target = self
        automatic.representedObject = 0
        automatic.state = Microphones.selectedChoice() == nil ? .on : .off
        microphoneMenu.addItem(automatic)
        microphoneMenu.addItem(.separator())
        let chosen = Microphones.selectedChoice()
        for device in Microphones.inputDevices() {
            let item = NSMenuItem(title: device.name, action: #selector(selectMicrophone(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = Int(device.id)
            item.state = (chosen == device.id) ? .on : .off
            microphoneMenu.addItem(item)
        }
    }

    @objc private func selectMicrophone(_ sender: NSMenuItem) {
        guard let id = sender.representedObject as? Int else { return }
        Microphones.select(id == 0 ? nil : AudioDeviceID(id))
        Log.write("microphone selected=\(id == 0 ? "automatic" : String(id))")
    }

    @objc private func copyLast() {
        if let t = lastTranscript { Paster.copy(t) }
    }

    private lazy var menuMark: NSImage? = {
        guard let url = Bundle.main.url(forResource: "Mark", withExtension: "svg"),
              let image = NSImage(contentsOf: url) else { return nil }
        image.isTemplate = true
        return image
    }()

    private func setTitle(_ title: String) {
        DispatchQueue.main.async {
            guard let button = self.statusItem.button else { return }
            button.image = title.hasPrefix("T") ? self.menuMark : nil
            button.imagePosition = .imageLeading
            button.title = button.image == nil ? title : String(title.dropFirst())
            button.setAccessibilityLabel("TinyDictate " + button.title)
        }
    }

    private func startHotkey() {
        monitor = HotkeyMonitor()
        monitor.onOptionDown = { [weak self] in self?.startDictation() }
        monitor.onOptionUp = { [weak self] in self?.finishDictation() }
        monitor.onCancel = { [weak self] in self?.cancel() }
        monitor.onDiscardCorrection = { [weak self] in self?.watch.reset() }
        monitor.onUserInput = { [weak self] in self?.noteUserInput() }
        if !Permissions.granted {
            Log.write("permission not granted (\(Permissions.listName))")
            state = .needsPermission
            setTitle("T🔒")
            updateMenuState()
            if !Permissions.isSplit {
                Permissions.request()
                // Below 27.3 the AX grant is live: poll until it flips.
                Timer.scheduledTimer(withTimeInterval: 2.0, repeats: true) { [weak self] timer in
                    guard let self = self else { timer.invalidate(); return }
                    if !self.hotkeyActive, Permissions.granted, self.monitor.start() {
                        Log.write("permission granted; event tap started")
                        self.hotkeyActive = true
                        if self.state == .needsPermission {
                            self.setState(.idle)
                            self.setTitle("T")
                        }
                        timer.invalidate()
                    }
                }
            } else {
                // 27.3's preflight only re-reads at launch; the menu offers Restart.
                // Don't trigger the consent screen at launch; the alert explains the
                // choice (allow, or keep using Ctrl+Option+Space + clipboard).
                showPermissionInstructions()
            }
            return
        }
        if !monitor.start() {
            Log.write("event tap creation failed despite permission; requesting again")
            state = .needsPermission
            setTitle("T🔒")
            updateMenuState()
            return
        }
        Log.write("event tap started")
        hotkeyActive = true
    }

    private var idleState: State { hotkeyActive ? .idle : .needsPermission }
    private var idleTitle: String { hotkeyActive ? "T" : "T🔒" }

    private func startDictation() {
        guard (state == .idle || state == .needsPermission), transcriber != nil else {
            Log.write("startDictation ignored state=\(state)")
            return
        }
        watch.reset()
        Log.write("startDictation state=\(state)")
        setState(.recording)
        setTitle("●")
        Recorder.ensureMicPermission { [weak self] granted in
            guard let self = self else { return }
            Log.write("mic permission granted=\(granted)")
            if !granted {
                self.sounds.play("error")
                self.setState(self.idleState)
                self.setTitle(self.idleTitle)
                self.alert("Microphone access is needed. Allow Tiny Dictate in System Settings › Privacy & Security › Microphone.")
                return
            }
            do {
                try self.recorder.start()
                Log.write("recorder started")
                self.sounds.play("start")
                self.startHudDriver()
                self.hud.update(mode: .recording, level: CGFloat(self.recorder.level))
            } catch {
                Log.write("recorder start failed: \(error)")
                self.sounds.play("error")
                self.setState(self.idleState)
                self.setTitle(self.idleTitle)
                self.alert("Could not start recording: \(error.localizedDescription)")
            }
        }
    }

    private func finishDictation() {
        guard state == .recording else { return }
        let samples = recorder.stop()
        Log.write("finishDictation samples=\(samples.count) (\(Double(samples.count) / 16000.0) s)")
        stopHudDriver()
        sounds.play("stop")
        setState(.transcribing)
        setTitle("…")
        hud.update(mode: .transcribing, level: 0)
        // Drop taps shorter than ~0.1 s of audio.
        guard samples.count > 1600, let transcriber = transcriber else {
            Log.write("dictation too short or no model; dropped")
            hud.update(mode: .hidden, level: 0)
            setState(idleState)
            setTitle(idleTitle)
            return
        }
        let lang = self.lang
        let envScore = Float(ProcessInfo.processInfo.environment["TINYDICTATE_CONTEXT_SCORE"] ?? "") ?? 0
        // The focused window's title biases recognition toward its names (via AX when available).
        let frontPid = NSWorkspace.shared.frontmostApplication?.processIdentifier ?? 0
        let contextTitle = CaretSpacing.canRead ? CaretSpacing.focusedWindowTitle(pid: frontPid) : nil
        let contextText = CaretSpacing.canRead ? CaretSpacing.textBeforeCaret(pid: frontPid) : nil
        let learning = learn && lang == "en"
        let terms = learning ? vocabulary.active : []
        let revisionAtRelease = inputRevision
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let started = ProcessInfo.processInfo.systemUptime
            let text = transcriber.transcribe(samples, lang: lang, contextTitle: contextTitle,
                                              contextText: contextText, contextScore: envScore,
                                              vocabulary: terms) ?? ""
            let ms = Int((ProcessInfo.processInfo.systemUptime - started) * 1000)
            Log.write("recognition route=tiny characters=\(text.count) decodeMs=\(ms)")
            DispatchQueue.main.async { [weak self] in
                guard let self = self else { return }
                defer {
                    self.hud.update(mode: .hidden, level: 0)
                    self.setState(self.idleState)
                    self.setTitle(self.idleTitle)
                }
                if !text.isEmpty {
                    self.lastTranscript = text
                    // Do not paste into a different app or caret.
                    guard self.inputRevision == revisionAtRelease,
                          NSWorkspace.shared.frontmostApplication?.processIdentifier == frontPid else {
                        self.continuation.clear()
                        return
                    }
                    // Back-to-back dictations join as one sentence; otherwise one
                    // leading space if the caret asks for it.
                    let revision = self.inputRevision
                    var insertion = text
                    if let joined = self.continuation.join(revision: revision, next: text) {
                        insertion = joined
                    } else if CaretSpacing.canRead,
                              let previous = CaretSpacing.charBeforeCaret(pid: frontPid),
                              SmartSpacing.needsLeadingSpace(previous: previous, text: text) {
                        insertion = " " + text
                    }
                    let site = learning && self.learn && insertion.utf16.count <= 1000 ? PasteSite.current(frontPid) : nil
                    if Paster.paste(insertion) {
                        self.continuation.record(revision: revision, inserted: insertion)
                        if let site {
                            self.watch.pasted(insertion: insertion,
                                              vocabulary: self.vocabulary, read: site.read)
                        }
                    } else {
                        // No keystroke permission: keep the transcript on the clipboard.
                        Paster.copy(text)
                        self.continuation.clear()
                        if !self.warnedAboutPaste {
                            self.warnedAboutPaste = true
                            self.showPermissionInstructions()
                        }
                    }
                }
            }
        }
    }

    private func startHudDriver() {
        stopHudDriver()
        let timer = Timer(timeInterval: 1.0 / 60.0, repeats: true) { [weak self] _ in
            guard let self = self, self.state == .recording else { return }
            self.hud.update(mode: .recording, level: CGFloat(self.recorder.level))
        }
        RunLoop.main.add(timer, forMode: .common)
        hudTimer = timer
    }

    private func stopHudDriver() {
        hudTimer?.invalidate()
        hudTimer = nil
    }

    private func cancel() {
        guard state == .recording else { return }
        _ = recorder.stop()
        stopHudDriver()
        sounds.play("cancel")
        hud.update(mode: .hidden, level: 0)
        setState(idleState)
        setTitle(idleTitle)
    }

    private func noteUserInput() {
        inputRevision &+= 1
        watch.input()
    }

    private func alert(_ message: String) {
        let a = NSAlert()
        a.messageText = "Tiny Dictate"
        a.informativeText = message
        a.runModal()
    }
}

// MARK: - Headless self-test: --selftest <f32le-file> [--lang en]

private func runSelfTest(path: String, lang: String) {
    let dir = URL(fileURLWithPath: CommandLine.arguments[0])
        .deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("Resources/models")
    var beam: UInt32 = 16
    if let i = CommandLine.arguments.firstIndex(of: "--beam"), i + 1 < args.count,
       let b = UInt32(args[i + 1]) { beam = b }
    let t = Transcriber(modelPath: dir.appendingPathComponent("model.tzf").path,
                        vadPath: dir.appendingPathComponent("silero_vad.onnx").path,
                        paraPath: dir.appendingPathComponent("tinypar.tpar").path,
                        threads: 4, beam: beam)
    fputs("languages: \(t.languages)\n", stderr)
    guard let data = try? Data(contentsOf: URL(fileURLWithPath: path)) else {
        fputs("cannot read \(path)\n", stderr)
        exit(2)
    }
    let samples = data.withUnsafeBytes { raw -> [Float] in
        Array(raw.bindMemory(to: Float.self))
    }
    fputs("samples: \(samples.count) (\(Double(samples.count) / 16000.0) s)\n", stderr)
    let start = Date()
    let text = t.transcribe(samples, lang: lang) ?? ""
    fputs(String(format: "took %.2f s\n", Date().timeIntervalSince(start)), stderr)
    print(text)
}

let args = CommandLine.arguments
if args.count >= 2 && args[1] == "--bench" {
    runBench(args)
}
if args.count >= 2 && args[1] == "--jointest" {
    var c = Continuation()
    c.record(revision: 0, inserted: "Hello world")
    print(c.join(revision: 0, next: "how are you") ?? "<nil>")
    print(c.join(revision: 1, next: "how are you") ?? "<nil>")
    c.record(revision: 0, inserted: "Hello world.")
    print(c.join(revision: 0, next: "how are you") ?? "<nil>")
    c.record(revision: 0, inserted: "This is")
    print(c.join(revision: 0, next: "And that is it") ?? "<nil>")
    c.record(revision: 0, inserted: "Check this:")
    print(c.join(revision: 0, next: "and that") ?? "<nil>")
    c.record(revision: 0, inserted: "Done.")
    print(c.join(revision: 0, next: "PR is ready") ?? "<nil>")
    c.record(revision: 0, inserted: "See")
    print(c.join(revision: 0, next: ", then continue") ?? "<nil>")
    c.record(revision: 0, inserted: "hello")
    print(c.join(revision: 0, next: " world") ?? "<nil>")
    exit(0)
}
if args.count >= 3 && args[1] == "--selftest" {
    var lang = "en"
    if let i = args.firstIndex(of: "--lang"), i + 1 < args.count { lang = args[i + 1] }
    runSelfTest(path: args[2], lang: lang)
    exit(0)
}

let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let delegate = AppDelegate()
app.delegate = delegate
app.run()
