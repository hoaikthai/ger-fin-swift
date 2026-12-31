import Foundation

@MainActor
final class ShortcutRunLog {
    private let fileURL: URL
    private let limit: Int
    private let readData: (URL) throws -> Data
    private var loaded: [ShortcutRunEntry]?
    private var unsaved: [ShortcutRunEntry] = []

    init(fileURL: URL, limit: Int = 100, readData: @escaping (URL) throws -> Data = { try Data(contentsOf: $0) }) {
        self.fileURL = fileURL
        self.limit = limit
        self.readData = readData
    }

    var entries: [ShortcutRunEntry] { current() }

    func append(_ entry: ShortcutRunEntry) {
        unsaved = Array(([entry] + unsaved).prefix(limit))
        _ = current()
    }

    func clear() {
        try? FileManager.default.removeItem(at: fileURL)
        unsaved = []
        loaded = []
        save([])
    }

    static func defaultURL() -> URL {
        let directory = URL.applicationSupportDirectory
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory.appending(path: "shortcut-log.json")
    }

    private func current() -> [ShortcutRunEntry] {
        if loaded == nil { loaded = readStored() }
        guard let stored = loaded else { return unsaved }
        guard !unsaved.isEmpty else { return stored }
        let merged = Array((unsaved + stored).prefix(limit))
        unsaved = []
        save(merged)
        return merged
    }

    private func save(_ entries: [ShortcutRunEntry]) {
        loaded = entries
        guard let data = try? JSONEncoder().encode(entries) else { return }
        try? data.write(to: fileURL, options: .atomic)
    }

    private func readStored() -> [ShortcutRunEntry]? {
        let data: Data
        do {
            data = try readData(fileURL)
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile || error.code == .fileNoSuchFile {
            return []
        } catch {
            return nil
        }
        return (try? JSONDecoder().decode([ShortcutRunEntry].self, from: data)) ?? []
    }
}
