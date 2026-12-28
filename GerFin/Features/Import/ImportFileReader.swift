import Foundation

protocol ImportFileReading: Sendable {
    func read(_ url: URL) async throws -> Data
}

enum ImportFileError: Error, Equatable {
    case tooLarge
}

struct LiveImportFileReader: ImportFileReading {
    var maxSize = ImportFlowModel.maxFileSize

    @concurrent func read(_ url: URL) async throws -> Data {
        let isAccessing = url.startAccessingSecurityScopedResource()
        defer {
            if isAccessing { url.stopAccessingSecurityScopedResource() }
        }
        if let size = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize, size > maxSize {
            throw ImportFileError.tooLarge
        }
        return try Data(contentsOf: url)
    }
}

struct FixedImportFile: ImportFileReading {
    let data: Data

    func read(_ url: URL) async throws -> Data { data }
}
