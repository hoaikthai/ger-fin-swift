import CoreData
import Foundation

enum StoreRecovery {
    private static let sqliteCorruptionCodes: Set<Int> = [11, 26]
    private static let siblingSuffixes = ["", "-shm", "-wal"]

    static func isCorruption(_ error: any Error) -> Bool {
        var pending: [any Error] = [error]
        var visited = 0
        while let next = pending.popLast(), visited < 32 {
            visited += 1
            let nsError = next as NSError
            if nsError.domain == NSCocoaErrorDomain, nsError.code == NSFileReadCorruptFileError { return true }
            if nsError.domain == NSSQLiteErrorDomain, sqliteCorruptionCodes.contains(nsError.code) { return true }
            if let underlying = nsError.userInfo[NSUnderlyingErrorKey] as? NSError { pending.append(underlying) }
            if let detailed = nsError.userInfo[NSDetailedErrorsKey] as? [NSError] { pending.append(contentsOf: detailed) }
            pending.append(contentsOf: Mirror(reflecting: next).children.compactMap { $0.value as? any Error })
        }
        return false
    }

    static func isReadable(_ url: URL) -> Bool {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return false }
        defer { try? handle.close() }
        return (try? handle.read(upToCount: 16)) != nil
    }

    static func moveAside(_ url: URL, at date: Date) throws {
        let suffix = ".corrupt-\(Int(date.timeIntervalSince1970))"
        let manager = FileManager.default
        for sibling in siblingSuffixes {
            let path = url.path(percentEncoded: false) + sibling
            guard manager.fileExists(atPath: path) else { continue }
            try manager.moveItem(atPath: path, toPath: path + suffix)
        }
    }
}
