import Foundation

protocol ImportFileReading: Sendable {
    func read(_ url: URL) async throws -> Data
}

struct LiveImportFileReader: ImportFileReading {
    @concurrent func read(_ url: URL) async throws -> Data {
        let isAccessing = url.startAccessingSecurityScopedResource()
        defer {
            if isAccessing { url.stopAccessingSecurityScopedResource() }
        }
        return try Data(contentsOf: url)
    }
}

struct FixedImportFile: ImportFileReading {
    let data: Data

    func read(_ url: URL) async throws -> Data { data }
}
