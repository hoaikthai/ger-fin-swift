import Foundation

@MainActor
final class ShortcutRunLog {
    private let fileURL: URL
    private let limit: Int
    private var loaded: [ShortcutRunEntry]?

    init(fileURL: URL, limit: Int = 100) {
        self.fileURL = fileURL
        self.limit = limit
    }

    private(set) var entries: [ShortcutRunEntry] {
        get {
            if let loaded { return loaded }
            let read = Self.read(from: fileURL)
            loaded = read
            return read
        }
        set {
            loaded = newValue
            Self.write(newValue, to: fileURL)
        }
    }

    func append(_ entry: ShortcutRunEntry) {
        entries = Array(([entry] + entries).prefix(limit))
    }

    func clear() {
        entries = []
    }

    static func defaultURL() -> URL {
        let directory = URL.applicationSupportDirectory
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory.appending(path: "shortcut-log.json")
    }

    private static func read(from url: URL) -> [ShortcutRunEntry] {
        guard let data = try? Data(contentsOf: url) else { return [] }
        return (try? JSONDecoder().decode([ShortcutRunEntry].self, from: data)) ?? []
    }

    private static func write(_ entries: [ShortcutRunEntry], to url: URL) {
        guard let data = try? JSONEncoder().encode(entries) else { return }
        try? data.write(to: url, options: .atomic)
    }
}
