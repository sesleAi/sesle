import AppKit
import ApplicationServices
import CoreGraphics
import Foundation

/// macOS permission handling for macOS 27+ (macOS 27.3 split the old
/// Accessibility grant in two):
/// - 27.3 split the old Accessibility grant: the Accessibility list now holds
///   assistive technologies, while listening for shortcuts and posting key
///   events (⌘V) live under "System & App Protection Override", requested with
///   `CGRequestPostEventAccess()` and checked with `CGPreflightPostEventAccess()`.
/// - 27.0–27.2 renamed that Accessibilty list to "Device Control and Data Access".
/// - Before 27.0 the Accessibility grant covers both.
enum Permissions {
    static var isSplit: Bool {
        ProcessInfo.processInfo.isOperatingSystemAtLeast(
            OperatingSystemVersion(majorVersion: 27, minorVersion: 3, patchVersion: 0))
    }

    private static var accessibilityRenamed: Bool {
        ProcessInfo.processInfo.isOperatingSystemAtLeast(
            OperatingSystemVersion(majorVersion: 27, minorVersion: 0, patchVersion: 0))
    }

    /// The System Settings list the app must be allowed in.
    static var listName: String {
        if isSplit { return "System & App Protection Override" }
        if accessibilityRenamed { return "Device Control and Data Access" }
        return "Accessibility"
    }

    /// Whether macOS lets this process listen for shortcuts and post key events.
    static var granted: Bool {
        if isSplit {
            return CGPreflightPostEventAccess()
        }
        return AXIsProcessTrusted()
    }

    /// Asks macOS for the permission. On 27.3 this shows the Privacy & Security
    /// notification that adds the app to System & App Protection Override and
    /// makes it appear in that list.
    static func request() {
        if isSplit {
            _ = CGRequestPostEventAccess()
        } else {
            let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
            _ = AXIsProcessTrustedWithOptions([key: true] as CFDictionary)
        }
    }

    /// Requests the permission and opens the right System Settings pane.
    static func openSettings() {
        request()
        let url = URL(string: "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension?Privacy_Accessibility")!
        NSWorkspace.shared.open(url)
    }

    // The running app can retain its original preflight result. Ask a fresh
    // process of the same signed executable, without requesting access again.
    static func checkAfterChange(_ completion: @escaping (Bool) -> Void) {
        guard let binary = Bundle.main.executableURL else { completion(false); return }
        let task = Process()
        task.executableURL = binary
        task.arguments = ["--preflight-shortcut"]
        task.terminationHandler = { process in
            let allowed = process.terminationReason == .exit && process.terminationStatus == 0
            DispatchQueue.main.async { completion(allowed) }
        }
        do { try task.run() } catch { completion(false) }
    }

    /// Quits and reopens the app after this process exits. Needed on 27.3
    /// because `CGPreflightPostEventAccess()` keeps its launch-time answer:
    /// a grant made while the app runs shows only after a restart.
    static func restart() {
        let bundle = Bundle.main.bundlePath
        let pid = ProcessInfo.processInfo.processIdentifier
        let task = Process()
        task.launchPath = "/bin/sh"
        task.arguments = [
            "-c",
            "pid=$1; while kill -0 \"$pid\" 2>/dev/null; do sleep 0.1; done; exec /usr/bin/open \"$2\"",
            "tinydictate-relaunch",
            "\(pid)",
            bundle,
        ]
        do {
            try task.run()
            exit(0)
        } catch {
            let alert = NSAlert()
            alert.messageText = "Restart Tiny Dictate manually"
            alert.informativeText = "Quit Tiny Dictate from the menu bar, then open it again from Applications."
            alert.runModal()
        }
    }
}
