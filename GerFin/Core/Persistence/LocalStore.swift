import Foundation
import Observation
import os
import SwiftData

/// The app's SwiftData store. Everything runs on the main actor with one context, so the
/// writer and the sync engine never race on stale copies of the same row.
@MainActor
@Observable
final class LocalStore {
    /// Increments after every save, so views can recompute derived data.
    private(set) var revision = 0

    @ObservationIgnored private let container: ModelContainer
    var context: ModelContext { container.mainContext }

    private static let schema = Schema(versionedSchema: LocalStoreSchemaV2.self)
    private static let logger = Logger(subsystem: "com.gerfin.app", category: "store")

    convenience init(inMemory: Bool) throws {
        try self.init(configuration: ModelConfiguration(schema: Self.schema, isStoredInMemoryOnly: inMemory))
    }

    convenience init(url: URL?) throws {
        try self.init(configuration: Self.configuration(url: url))
    }

    private init(configuration: ModelConfiguration) throws {
        container = try ModelContainer(for: Self.schema, migrationPlan: LocalStoreMigrationPlan.self,
                                       configurations: configuration)
    }

    static func configuration(url: URL?) -> ModelConfiguration {
        guard let url else { return ModelConfiguration(schema: schema, isStoredInMemoryOnly: false) }
        return ModelConfiguration(schema: schema, url: url)
    }

    static func openRecovering(at url: URL? = nil) -> LocalStore {
        let location = configuration(url: url).url
        do {
            return try LocalStore(url: location)
        } catch {
            logger.error("Local store failed to open, recreating it: \(String(describing: error), privacy: .public)")
            removeStoreFiles(at: location)
        }
        do {
            return try LocalStore(url: location)
        } catch {
            fatalError("Cannot open the local database: \(error)")
        }
    }

    private static func removeStoreFiles(at url: URL) {
        for suffix in ["", "-shm", "-wal"] {
            let file = URL(filePath: url.path(percentEncoded: false) + suffix)
            do {
                try FileManager.default.removeItem(at: file)
            } catch CocoaError.fileNoSuchFile {
                continue
            } catch {
                logger.error("Cannot remove \(file.lastPathComponent, privacy: .public): \(String(describing: error), privacy: .public)")
            }
        }
    }

    func state() throws -> SyncState {
        if let existing = try context.fetch(FetchDescriptor<SyncState>()).first { return existing }
        let created = SyncState()
        context.insert(created)
        return created
    }

    func record(_ table: SyncEntity, id: String) throws -> EntityRecord? {
        let name = table.rawValue
        var descriptor = FetchDescriptor<EntityRecord>(predicate: #Predicate { $0.table == name && $0.rowId == id })
        descriptor.fetchLimit = 1
        return try context.fetch(descriptor).first
    }

    func records(_ table: SyncEntity, includeDeleted: Bool = false) throws -> [EntityRecord] {
        let name = table.rawValue
        let predicate = includeDeleted
            ? #Predicate<EntityRecord> { $0.table == name }
            : #Predicate<EntityRecord> { $0.table == name && $0.deletedLocally == false }
        return try context.fetch(FetchDescriptor(predicate: predicate, sortBy: [SortDescriptor(\.rowId)]))
    }

    /// Live transactions with `start <= date < end`, newest first.
    func transactionRecords(from start: Date, to end: Date) throws -> [EntityRecord] {
        let name = SyncEntity.transaction.rawValue
        let descriptor = FetchDescriptor<EntityRecord>(
            predicate: #Predicate { $0.table == name && $0.deletedLocally == false && $0.date >= start && $0.date < end },
            sortBy: [SortDescriptor(\.date, order: .reverse)]
        )
        return try context.fetch(descriptor)
    }

    func latestTransactionRecords(limit: Int) throws -> [EntityRecord] {
        let name = SyncEntity.transaction.rawValue
        var descriptor = FetchDescriptor<EntityRecord>(
            predicate: #Predicate { $0.table == name && $0.deletedLocally == false },
            sortBy: [SortDescriptor(\.date, order: .reverse)]
        )
        descriptor.fetchLimit = limit
        return try context.fetch(descriptor)
    }

    func changes() throws -> [PendingChange] {
        try context.fetch(FetchDescriptor<PendingChange>(sortBy: [SortDescriptor(\.seq)]))
    }

    func changes(status: ChangeStatus) throws -> [PendingChange] {
        let raw = status.rawValue
        return try context.fetch(FetchDescriptor<PendingChange>(predicate: #Predicate { $0.status == raw },
                                                                sortBy: [SortDescriptor(\.seq)]))
    }

    func change(seq: Int64) throws -> PendingChange? {
        var descriptor = FetchDescriptor<PendingChange>(predicate: #Predicate { $0.seq == seq })
        descriptor.fetchLimit = 1
        return try context.fetch(descriptor).first
    }

    /// Changes touching a row, oldest first (a transfer change touches both legs).
    func changes(forRow id: String) throws -> [PendingChange] {
        try changes().filter { $0.rowIds.contains(id) }
    }

    func hasChanges(forRow id: String) throws -> Bool {
        try !changes(forRow: id).isEmpty
    }

    func nextChangeSeq() throws -> Int64 {
        let state = try state()
        let seq = state.nextChangeSeq
        state.nextChangeSeq += 1
        return seq
    }

    func rates() throws -> [String: Double] {
        guard let data = try state().ratesJSON else { return [:] }
        return try JSONCoding.decoder.decode([String: Double].self, from: data)
    }

    func setRates(_ rates: [String: Double]) throws {
        try state().ratesJSON = try JSONEncoder().encode(rates)
    }

    func save() throws {
        try context.save()
        revision += 1
    }

    /// Deletes every synced row, queued change and sync bookmark (log out / different user).
    func wipe() throws {
        try context.delete(model: EntityRecord.self)
        try context.delete(model: PendingChange.self)
        try context.delete(model: SyncState.self)
        try save()
    }
}
