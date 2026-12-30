import Foundation
import Observation
import SwiftData
import os

/// The app's SwiftData store. Everything runs on the main actor with one context, so the
/// writer and the sync engine never race on stale copies of the same row.
@MainActor
@Observable
final class LocalStore {
    private(set) var revision = 0
    @ObservationIgnored private var ratesChanged = false

    @ObservationIgnored private let container: ModelContainer
    var context: ModelContext { container.mainContext }

    private static let schema = Schema(versionedSchema: LocalStoreSchemaV3.self)
    private static let logger = Logger(subsystem: "com.gerfin.app", category: "store")

    convenience init(inMemory: Bool) throws {
        try self.init(configuration: ModelConfiguration(schema: Self.schema, isStoredInMemoryOnly: inMemory))
    }

    convenience init(url: URL?) throws {
        try self.init(configuration: Self.configuration(url: url))
    }

    private init(configuration: ModelConfiguration) throws {
        container = try ModelContainer(
            for: Self.schema, migrationPlan: LocalStoreMigrationPlan.self,
            configurations: configuration)
    }

    static func configuration(url: URL?) -> ModelConfiguration {
        guard let url else { return ModelConfiguration(schema: schema, isStoredInMemoryOnly: false) }
        return ModelConfiguration(schema: schema, url: url)
    }

    static func openRecovering(at url: URL? = nil, now: Date = .now) throws -> LocalStore {
        let location = configuration(url: url).url
        do {
            return try LocalStore(url: location)
        } catch let error where StoreRecovery.isCorruption(error) && StoreRecovery.isReadable(location) {
            logger.error("Local store is corrupt, moving it aside: \(String(describing: error), privacy: .public)")
            try StoreRecovery.moveAside(location, at: now)
            return try LocalStore(url: location)
        } catch let error where StoreRecovery.isMigrationFailure(error) && StoreRecovery.isReadable(location) {
            logger.error("Local store cannot migrate, moving it aside: \(String(describing: error), privacy: .public)")
            try StoreRecovery.moveAside(location, at: now, label: "unmigrated")
            return try LocalStore(url: location)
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
        let predicate =
            includeDeleted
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

    func oldestTransactionRecord() throws -> EntityRecord? {
        let name = SyncEntity.transaction.rawValue
        var descriptor = FetchDescriptor<EntityRecord>(
            predicate: #Predicate { $0.table == name && $0.deletedLocally == false },
            sortBy: [SortDescriptor(\.date, order: .forward)]
        )
        descriptor.fetchLimit = 1
        return try context.fetch(descriptor).first
    }

    func balancePendingRecords() throws -> [EntityRecord] {
        let name = SyncEntity.transaction.rawValue
        return try context.fetch(
            FetchDescriptor(
                predicate: #Predicate<EntityRecord> { $0.table == name && $0.balancePending == true },
                sortBy: [SortDescriptor(\.rowId)]))
    }

    func transactionRecords(eventId: String) throws -> [EntityRecord] {
        let name = SyncEntity.transaction.rawValue
        let target: String? = eventId
        return try context.fetch(
            FetchDescriptor(
                predicate: #Predicate<EntityRecord> { $0.table == name && $0.deletedLocally == false && $0.eventId == target },
                sortBy: [SortDescriptor(\.rowId)]))
    }

    func transactionCount(accountId: String) throws -> Int {
        let name = SyncEntity.transaction.rawValue
        let target: String? = accountId
        return try context.fetchCount(
            FetchDescriptor<EntityRecord>(
                predicate: #Predicate { $0.table == name && $0.deletedLocally == false && $0.accountId == target }))
    }

    func transactionCount(categoryId: String) throws -> Int {
        let name = SyncEntity.transaction.rawValue
        let target: String? = categoryId
        return try context.fetchCount(
            FetchDescriptor<EntityRecord>(
                predicate: #Predicate { $0.table == name && $0.deletedLocally == false && $0.categoryId == target }))
    }

    func transactionKeysReady() throws -> Bool {
        let name = SyncEntity.transaction.rawValue
        let filled = EntityRecord.keysFilled
        var descriptor = FetchDescriptor<EntityRecord>(
            predicate: #Predicate { $0.table == name && $0.deletedLocally == false && $0.keysVersion != filled })
        descriptor.fetchLimit = 1
        return try context.fetchCount(descriptor) == 0
    }

    func fillRecordKeys(batchSize: Int = 200) async {
        do {
            try retryFailedRecordKeys()
            while try fillRecordKeysBatch(size: batchSize) { await Task.yield() }
        } catch {
            context.rollback()
            Self.logger.error("Cannot fill record keys: \(String(describing: error), privacy: .public)")
        }
    }

    private func retryFailedRecordKeys() throws {
        guard !context.hasChanges else { return }
        let failed = EntityRecord.keysFailed
        let records = try context.fetch(FetchDescriptor<EntityRecord>(predicate: #Predicate { $0.keysVersion == failed }))
        guard !records.isEmpty else { return }
        for record in records { record.keysVersion = 0 }
        try context.save()
    }

    private func fillRecordKeysBatch(size: Int) throws -> Bool {
        guard !context.hasChanges else { return false }
        let unfilled = 0
        var descriptor = FetchDescriptor<EntityRecord>(predicate: #Predicate { $0.keysVersion == unfilled })
        descriptor.fetchLimit = size
        let records = try context.fetch(descriptor)
        guard !records.isEmpty else { return false }
        for record in records { record.fillKeys() }
        try context.save()
        return records.count == size
    }

    func changes() throws -> [PendingChange] {
        try context.fetch(FetchDescriptor<PendingChange>(sortBy: [SortDescriptor(\.seq)]))
    }

    func changes(status: ChangeStatus) throws -> [PendingChange] {
        let raw = status.rawValue
        return try context.fetch(
            FetchDescriptor<PendingChange>(
                predicate: #Predicate { $0.status == raw },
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
        guard (try? self.rates()) != rates else { return }
        try state().ratesJSON = try JSONEncoder().encode(rates)
        ratesChanged = true
    }

    func save() throws {
        guard context.hasChanges else { return }
        let changesData =
            ratesChanged
            || [context.insertedModelsArray, context.changedModelsArray, context.deletedModelsArray]
                .joined().contains { !($0 is SyncState) }
        try context.save()
        ratesChanged = false
        if changesData { revision += 1 }
    }

    /// Deletes every synced row, queued change and sync bookmark (log out / different user).
    func wipe() throws {
        try context.delete(model: EntityRecord.self)
        try context.delete(model: PendingChange.self)
        try context.delete(model: SyncState.self)
        try context.save()
        ratesChanged = false
        revision += 1
    }
}
