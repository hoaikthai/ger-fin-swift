import Foundation
import Observation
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

    init(inMemory: Bool) throws {
        let schema = Schema([EntityRecord.self, PendingChange.self, SyncState.self])
        let configuration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: inMemory)
        container = try ModelContainer(for: schema, configurations: configuration)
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
        return try JSONDecoder().decode([String: Double].self, from: data)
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
