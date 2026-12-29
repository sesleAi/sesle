import Foundation

enum CodingAgent: String, CaseIterable {
    case codex, pi, antigravity, claude, gemini

    var name: String {
        switch self {
        case .codex: return "Codex CLI"
        case .pi: return "Pi"
        case .antigravity: return "Antigravity"
        case .claude: return "Claude Code"
        case .gemini: return "Gemini CLI"
        }
    }

    var event: String { self == .gemini ? "BeforeAgent" : "UserPromptSubmit" }
    var command: String {
        let app = "/Applications/TinyDictate.app/Contents/MacOS/TinyDictate"
        let args = self == .codex ? "--codex-hook" : "--agent-hook \(rawValue)"
        let shell = #"if [ -S "$HOME/Library/Caches/TinyDictate-Hooks/\#(rawValue).sock" ] && [ -x \#(app) ]; then \#(app) \#(args); fi"#
        return self == .gemini ? shell + "; echo '{}'" : shell
    }
}

struct AgentIntegrations {
    private typealias Object = [String: Any]
    private let fm = FileManager.default
    var home = FileManager.default.homeDirectoryForCurrentUser
    var resources = (Bundle.main.resourceURL ?? Bundle.main.bundleURL).appendingPathComponent("Integrations")
    var environment = ProcessInfo.processInfo.environment

    func location(_ agent: CodingAgent) -> URL {
        func directory(_ key: String, _ fallback: String) -> URL {
            if let value = environment[key], value.hasPrefix("/") { return URL(fileURLWithPath: value) }
            return home.appendingPathComponent(fallback)
        }
        switch agent {
        case .codex: return directory("CODEX_HOME", ".codex").appendingPathComponent("hooks.json")
        case .pi: return directory("PI_CODING_AGENT_DIR", ".pi/agent").appendingPathComponent("extensions/tiny-dictate.ts")
        case .antigravity: return home.appendingPathComponent(".gemini/config/plugins/tiny-dictate")
        case .claude: return directory("CLAUDE_CONFIG_DIR", ".claude").appendingPathComponent("settings.json")
        case .gemini: return home.appendingPathComponent(".gemini/settings.json")
        }
    }

    var executableDirectories: [String] {
        [home.appendingPathComponent(".local/bin").path, "/opt/homebrew/bin", "/usr/local/bin",
                     home.appendingPathComponent(".npm-global/bin").path, home.appendingPathComponent(".bun/bin").path]
            + (environment["PATH"] ?? "").split(separator: ":").map(String.init)
    }

    func executable(_ name: String, in directories: [String]? = nil) -> URL? {
        (directories ?? executableDirectories).filter { $0.hasPrefix("/") }
            .map { URL(fileURLWithPath: $0).appendingPathComponent(name) }
            .first { url in
                var directory: ObjCBool = false
                return fm.fileExists(atPath: url.path, isDirectory: &directory) && !directory.boolValue
                    && fm.isExecutableFile(atPath: url.path)
            }
    }

    // Configuration files often outlive an uninstall. Only list runnable agents.
    func installedAgents(in directories: [String]? = nil, applications: [URL]? = nil) -> [CodingAgent] {
        let roots = applications ?? [URL(fileURLWithPath: "/Applications"), home.appendingPathComponent("Applications")]
        return CodingAgent.allCases.filter { agent in
            if agent == .antigravity {
                return roots.contains { root in
                    let url = root.appendingPathComponent("Antigravity.app")
                    guard let bundle = Bundle(url: url), bundle.bundleIdentifier == "com.google.antigravity",
                          let binary = bundle.executableURL else { return false }
                    return fm.isExecutableFile(atPath: binary.path)
                }
            }
            return executable(agent.rawValue, in: directories) != nil
        }
    }

    func configured(_ agent: CodingAgent) -> Bool {
        let url = location(agent)
        guard fm.fileExists(atPath: url.path) else { return false }
        switch agent {
        case .pi: return fm.contentsEqual(atPath: url.path, andPath: resources.appendingPathComponent("tiny-dictate.ts").path)
        case .antigravity: return fm.contentsEqual(atPath: url.path, andPath: resources.appendingPathComponent("Antigravity").path)
        default:
            guard let data = try? Data(contentsOf: url),
                  let root = try? JSONSerialization.jsonObject(with: data) as? Object,
                  let hooks = root["hooks"] as? Object, let groups = hooks[agent.event] as? [Object] else { return false }
            return groups.contains { group in
                (group["hooks"] as? [Object])?.contains { $0["command"] as? String == agent.command } == true
            }
        }
    }

    func set(_ agent: CodingAgent, enabled: Bool) throws {
        let url = location(agent)
        if (try? url.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink) == true {
            throw CocoaError(.fileWriteFileExists)
        }
        if agent == .pi || agent == .antigravity {
            let installed = configured(agent)
            if fm.fileExists(atPath: url.path) && !installed { throw CocoaError(.fileWriteFileExists) }
            guard installed != enabled else { return }
            if agent == .pi {
                if enabled {
                    try fm.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
                    try fm.copyItem(at: resources.appendingPathComponent("tiny-dictate.ts"), to: url)
                } else { try fm.removeItem(at: url) }
            } else {
                guard let agy = executable("agy") else {
                    throw NSError(domain: "TinyDictate", code: 1, userInfo: [NSLocalizedDescriptionKey: "Install the Antigravity CLI (agy) to manage its plugin."])
                }
                let process = Process()
                process.executableURL = agy
                process.arguments = enabled ? ["plugin", "install", resources.appendingPathComponent("Antigravity").path]
                                            : ["plugin", "uninstall", "tiny-dictate"]
                process.environment = environment.merging(["HOME": home.path]) { _, new in new }
                process.standardInput = FileHandle.nullDevice
                process.standardOutput = FileHandle.nullDevice
                process.standardError = FileHandle.nullDevice
                try process.run()
                process.waitUntilExit()
                guard process.terminationStatus == 0, configured(agent) == enabled else {
                    throw NSError(domain: "TinyDictate", code: 2, userInfo: [NSLocalizedDescriptionKey: "Antigravity could not update the plugin. Check your agy version."])
                }
            }
        } else {
            try updateJSON(at: url, agent: agent, enabled: enabled)
        }
    }

    func updateJSON(at url: URL, agent: CodingAgent, enabled: Bool) throws {
        let folder = url.deletingLastPathComponent()
        let exists = fm.fileExists(atPath: url.path)
        if !enabled && !exists { return }
        let data = exists ? try Data(contentsOf: url) : Data("{}".utf8)
        guard var root = try JSONSerialization.jsonObject(with: data) as? Object,
              var events = (root["hooks"] ?? Object()) as? Object,
              let groups = (events[agent.event] ?? [Object]()) as? [Object] else {
            throw CocoaError(.fileReadCorruptFile)
        }
        var resultGroups = [Object]()
        var found = false
        for var group in groups {
            guard let handlers = group["hooks"] as? [Object] else { throw CocoaError(.fileReadCorruptFile) }
            let keep = handlers.filter { $0["command"] as? String != agent.command }
            if keep.count != handlers.count {
                found = true
                if keep.isEmpty { continue }
                group["hooks"] = keep
            }
            resultGroups.append(group)
        }
        if found == enabled { return }
        if enabled {
            let handler: Object = ["type": "command", "command": agent.command, "timeout": agent == .gemini ? 2000 : 2]
            resultGroups.append(["hooks": [handler]])
        }
        if resultGroups.isEmpty { events.removeValue(forKey: agent.event) }
        else { events[agent.event] = resultGroups }
        root["hooks"] = events
        let result = try JSONSerialization.data(withJSONObject: root, options: [.prettyPrinted, .withoutEscapingSlashes])
        try fm.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        if exists {
            guard try url.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink == false,
                  try Data(contentsOf: url) == data else { throw CocoaError(.fileWriteFileExists) }
            try fm.copyItem(at: url, to: folder.appendingPathComponent("\(url.lastPathComponent).tinydictate-\(UUID().uuidString).bak"))
        }
        try result.write(to: url, options: .atomic)
        try fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
    }
}
