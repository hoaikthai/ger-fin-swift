import CoreData
import Foundation
import SwiftData

enum StoreRecovery {
    private static let sqliteCorruptionCodes: Set<Int> = [11, 26]
    private static let siblingSuffixes = ["", "-shm", "-wal"]

    private static let migrationCodes: Set<Int> = [
        134020, 134100, 134110, 134111, 134130, 134140, 134170, 134190, 134504,
    ]
    private static var migrationErrors: [SwiftDataError] {
        #if compiler(>=6.4)
            guard #available(iOS 27, *) else { return [.unknownSchema, .backwardMigration] }
            return [.unknownDataStoreSchema, .unknownSchema, .backwardMigration]
        #else
            return [.unknownSchema, .backwardMigration]
        #endif
    }

    static func isCorruption(_ error: any Error) -> Bool {
        chain(of: error).contains { next in
            let nsError = next as NSError
            if nsError.domain == NSCocoaErrorDomain, nsError.code == NSFileReadCorruptFileError { return true }
            return nsError.domain == NSSQLiteErrorDomain && sqliteCorruptionCodes.contains(nsError.code)
        }
    }

    static func isMigrationFailure(_ error: any Error) -> Bool {
        chain(of: error).contains { next in
            if let swiftData = next as? SwiftDataError, migrationErrors.contains(swiftData) { return true }
            let nsError = next as NSError
            return nsError.domain == NSCocoaErrorDomain && migrationCodes.contains(nsError.code)
        }
    }

    private static func chain(of error: any Error) -> [any Error] {
        var pending: [any Error] = [error]
        var visited: [any Error] = []
        while let next = pending.popLast(), visited.count < 32 {
            visited.append(next)
            let nsError = next as NSError
            if let underlying = nsError.userInfo[NSUnderlyingErrorKey] as? NSError { pending.append(underlying) }
            if let detailed = nsError.userInfo[NSDetailedErrorsKey] as? [NSError] { pending.append(contentsOf: detailed) }
            pending.append(contentsOf: Mirror(reflecting: next).children.compactMap { $0.value as? any Error })
        }
        return visited
    }

    static func isReadable(_ url: URL) -> Bool {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return false }
        defer { try? handle.close() }
        return (try? handle.read(upToCount: 16)) != nil
    }

    static func moveAside(_ url: URL, at date: Date, label: String = "corrupt") throws {
        let suffix = ".\(label)-\(Int(date.timeIntervalSince1970))"
        let manager = FileManager.default
        for sibling in siblingSuffixes {
            let path = url.path(percentEncoded: false) + sibling
            guard manager.fileExists(atPath: path) else { continue }
            try manager.moveItem(atPath: path, toPath: path + suffix)
        }
    }
}
