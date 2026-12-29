import Foundation

/// The speech models in the bundle. A pack is named after its languages
/// ("tr-az.tzf"), and only one pack is in memory at a time.
struct ModelPacks {
    private let files: [URL]

    init(directory: URL) {
        let found = (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? []
        self.init(files: found)
    }

    init(files: [URL]) {
        self.files = files.filter { $0.pathExtension == "tzf" }.sorted { $0.path < $1.path }
    }

    private static func codes(_ file: URL) -> [String] {
        file.deletingPathExtension().lastPathComponent.split(separator: "-").map(String.init)
    }

    /// Turkish first, then English, then the rest in a stable order.
    var languages: [String] {
        var seen = Set<String>()
        let all = files.flatMap(Self.codes).filter { seen.insert($0).inserted }
        let first = ["tr", "en"].filter(all.contains)
        return first + all.filter { !first.contains($0) }
    }

    func file(for language: String) -> URL? {
        files.first { Self.codes($0).contains(language) }
    }
}
