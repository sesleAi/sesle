import Foundation
import Darwin

/// One local datagram endpoint, open only while waiting for a submitted prompt.
/// The command is silent on all paths so it cannot inject text into Codex.
final class PromptHook {
    private static let directory = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/Caches/TinyDictate-Hooks")
    static var path: String { path(for: .codex) }
    static func path(for agent: CodingAgent) -> String {
        directory.appendingPathComponent(agent.rawValue + ".sock").path
    }
    private let source: DispatchSourceRead
    private let endpoint: String

    private static func address(_ path: String, _ body: (UnsafePointer<sockaddr>, socklen_t) -> Int32) -> Int32 {
        var addr = sockaddr_un()
        let bytes = Array(path.utf8) + [UInt8(0)]
        guard bytes.count <= MemoryLayout.size(ofValue: addr.sun_path) else { return -1 }
        addr.sun_family = sa_family_t(AF_UNIX)
        addr.sun_len = UInt8(MemoryLayout<sockaddr_un>.size)
        withUnsafeMutableBytes(of: &addr.sun_path) { $0.copyBytes(from: bytes) }
        return withUnsafePointer(to: &addr) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                body($0, socklen_t(MemoryLayout<sockaddr_un>.size))
            }
        }
    }

    init?(path: String = PromptHook.path, receive: @escaping (String) -> Void) {
        let folder = URL(fileURLWithPath: path).deletingLastPathComponent().path
        var info = stat()
        guard mkdir(folder, 0o700) == 0 || errno == EEXIST,
              lstat(folder, &info) == 0, info.st_uid == getuid(),
              info.st_mode & S_IFMT == S_IFDIR, info.st_mode & 0o077 == 0 else { return nil }
        let fd = socket(AF_UNIX, SOCK_DGRAM, 0)
        guard fd >= 0 else { return nil }
        if lstat(path, &info) == 0 && info.st_mode & S_IFMT == S_IFSOCK { unlink(path) }
        guard Self.address(path, { bind(fd, $0, $1) }) == 0 else { close(fd); return nil }
        endpoint = path
        source = DispatchSource.makeReadSource(fileDescriptor: fd, queue: .main)
        source.setEventHandler { [weak self] in
            guard self != nil else { return }
            var data = [UInt8](repeating: 0, count: 2049)
            let n = recv(fd, &data, 2049, MSG_DONTWAIT)
            guard (1...2048).contains(n), let text = String(bytes: data.prefix(n), encoding: .utf8) else { return }
            receive(text)
        }
        source.setCancelHandler { close(fd) }
        source.resume()
    }

    deinit {
        source.cancel()
        unlink(endpoint)
    }

    static func send(_ input: Data, path: String = PromptHook.path, event: String = "UserPromptSubmit") {
        guard input.count <= 65536,
              let object = try? JSONSerialization.jsonObject(with: input) as? [String: Any],
              object["hook_event_name"] as? String == event,
              let prompt = object["prompt"] as? String, (1...2048).contains(prompt.utf8.count) else { return }
        let fd = socket(AF_UNIX, SOCK_DGRAM, 0)
        guard fd >= 0 else { return }
        defer { close(fd) }
        guard address(path, { connect(fd, $0, $1) }) == 0 else { return }
        _ = Data(prompt.utf8).withUnsafeBytes { Darwin.send(fd, $0.baseAddress, $0.count, MSG_DONTWAIT) }
    }
}
