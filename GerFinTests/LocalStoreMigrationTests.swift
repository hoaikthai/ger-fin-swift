import Foundation
import SwiftData
import Testing

@testable import GerFin

@MainActor
final class LocalStoreMigrationTests {
    let directory: URL
    let url: URL

    init() throws {
        directory = FileManager.default.temporaryDirectory.appending(path: "LocalStoreMigrationTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        url = directory.appending(path: "test.store")
    }

    deinit {
        try? FileManager.default.removeItem(at: directory)
    }

    private func files() throws -> [String] {
        try FileManager.default.contentsOfDirectory(atPath: directory.path(percentEncoded: false)).sorted()
    }

    private func v2Record(_ table: SyncEntity, _ row: some SyncDTO) throws -> LocalStoreSchemaV2.EntityRecord {
        let stored = try StoredRow(row)
        return LocalStoreSchemaV2.EntityRecord(table: table.rawValue, rowId: stored.id, json: stored.json, date: stored.date)
    }

    private func writeV2Store() throws {
        let schema = Schema(versionedSchema: LocalStoreSchemaV2.self)
        let container = try ModelContainer(for: schema, configurations: ModelConfiguration(schema: schema, url: url))
        let context = ModelContext(container)
        context.insert(try v2Record(.account, Fixtures.account("a1")))
        context.insert(
            try v2Record(.transaction, Fixtures.transaction("t1", account: "a1", category: "c1", eventId: "e1")))
        context.insert(try v2Record(.transaction, Fixtures.transaction("t2", account: "a1", category: "c2")))
        let pending = try v2Record(.transaction, Fixtures.transaction("t3", account: "a2", category: "c1"))
        pending.serverJSON = nil
        pending.balancePending = true
        context.insert(pending)
        let change = LocalStoreSchemaV2.PendingChange(
            seq: 5, target: ChangeTarget.transaction.rawValue, rowId: "t3",
            kind: ChangeKind.create.rawValue, payload: Data("{}".utf8))
        change.lastStatus = 500
        change.attempts = 1
        context.insert(change)
        let state = LocalStoreSchemaV2.SyncState()
        state.cursor = 42
        state.nextChangeSeq = 6
        state.needsFullPull = true
        context.insert(state)
        try context.save()
    }

    @Test func shippedV2StoreMigratesWithDataAndQueuedChangesIntact() throws {
        try writeV2Store()

        let store = try LocalStore.openRecovering(at: url)

        #expect(try store.records(.transaction).map(\.rowId) == ["t1", "t2", "t3"])
        #expect(try store.records(.account).map(\.rowId) == ["a1"])
        let pending = try #require(try store.record(.transaction, id: "t3"))
        #expect(pending.balancePending)
        #expect(pending.serverJSON == nil)
        let change = try #require(try store.changes().first)
        #expect(change.seq == 5)
        #expect(change.rowId == "t3")
        #expect(change.lastStatus == 500)
        #expect(change.attempts == 1)
        let state = try store.state()
        #expect(state.cursor == 42)
        #expect(state.nextChangeSeq == 6)
        #expect(state.needsFullPull)
        #expect(try files().allSatisfy { !$0.contains(".corrupt-") && !$0.contains(".unmigrated-") })
    }

    @Test func migratedRowsStartUnfilledAndReadsStillWork() throws {
        try writeV2Store()

        let store = try LocalStore.openRecovering(at: url)
        let reader = LocalReader(store: store)

        #expect(try store.records(.transaction).allSatisfy { $0.keysVersion == 0 && $0.accountId == nil })
        #expect(try !store.transactionKeysReady())
        #expect(try reader.transactions(eventId: "e1").map(\.id) == ["t1"])
        #expect(try reader.transactionCount(accountId: "a1") == 2)
        #expect(try reader.categoryUsage(categoryId: "c1").transactions == 2)
    }

    @Test func fillingKeysBackfillsEveryRowInBatches() async throws {
        try writeV2Store()
        let store = try LocalStore.openRecovering(at: url)

        await store.fillRecordKeys(batchSize: 1)

        let t1 = try #require(try store.record(.transaction, id: "t1"))
        #expect(t1.keysVersion == EntityRecord.keysFilled)
        #expect(t1.accountId == "a1")
        #expect(t1.categoryId == "c1")
        #expect(t1.eventId == "e1")
        #expect(try store.record(.transaction, id: "t2")?.eventId == nil)
        #expect(try store.record(.account, id: "a1")?.keysVersion == EntityRecord.keysFilled)
        #expect(try store.transactionKeysReady())
        #expect(try store.transactionRecords(eventId: "e1").map(\.rowId) == ["t1"])
        #expect(try store.transactionCount(accountId: "a1") == 2)
        #expect(try store.transactionCount(categoryId: "c1") == 2)
    }

    @Test func filledKeysSurviveReopening() async throws {
        try writeV2Store()
        do {
            let store = try LocalStore.openRecovering(at: url)
            await store.fillRecordKeys()
        }

        let reopened = try LocalStore.openRecovering(at: url)

        #expect(try reopened.transactionKeysReady())
        #expect(try reopened.transactionCount(accountId: "a2") == 1)
    }

    @Test func fillingKeysKeepsTheRevision() async throws {
        try writeV2Store()
        let store = try LocalStore.openRecovering(at: url)
        let before = store.revision

        await store.fillRecordKeys()

        #expect(store.revision == before)
    }

    @Test func undecodableTransactionKeepsStrictCountsThrowing() async throws {
        let store = try Fixtures.store()
        try Fixtures.seed(store, [Fixtures.transaction("t1", account: "a1")])
        store.context.insert(
            EntityRecord(table: .transaction, stored: try StoredRow(Fixtures.category("bad")), confirmed: true))
        try store.save()
        let reader = LocalReader(store: store)

        await store.fillRecordKeys()

        #expect(try store.record(.transaction, id: "bad")?.keysVersion == EntityRecord.keysFailed)
        #expect(try !store.transactionKeysReady())
        #expect(throws: (any Error).self) { try reader.transactionCount(accountId: "a1") }
        #expect(throws: (any Error).self) { try reader.categoryUsage(categoryId: "cat-1") }
    }

    @Test func failedRowIsRetriedOnTheNextFill() async throws {
        let store = try Fixtures.store()
        try Fixtures.seed(store, [Fixtures.transaction("t9", account: "a9")])
        let record = try #require(try store.record(.transaction, id: "t9"))
        record.keysVersion = EntityRecord.keysFailed
        record.accountId = nil
        try store.save()

        await store.fillRecordKeys()

        #expect(record.keysVersion == EntityRecord.keysFilled)
        #expect(record.accountId == "a9")
        #expect(try store.transactionKeysReady())
    }

    @Test func replacedJSONFallsBackToStrictReadsUntilRefilled() async throws {
        let store = try Fixtures.store()
        try Fixtures.seed(store, [Fixtures.transaction("t1", account: "a1")])
        let record = try #require(try store.record(.transaction, id: "t1"))
        let reader = LocalReader(store: store)

        record.replaceJSON(try StoredRow(Fixtures.transaction("t1", account: "a2")).json)
        try store.save()

        #expect(try !store.transactionKeysReady())
        #expect(try reader.transactionCount(accountId: "a2") == 1)
        await store.fillRecordKeys()
        #expect(record.accountId == "a2")
        #expect(try store.transactionCount(accountId: "a2") == 1)
    }

    @Test func newAndEditedTransactionsCarryTheirKeys() throws {
        let store = try Fixtures.store()
        try Fixtures.seed(store, [Fixtures.transaction("t1", account: "a1", category: "c1", eventId: "e1")])
        let record = try #require(try store.record(.transaction, id: "t1"))
        #expect(record.keysVersion == EntityRecord.keysFilled)
        #expect(record.eventId == "e1")

        record.apply(try StoredRow(Fixtures.transaction("t1", account: "a2", category: "c2")))

        #expect(record.accountId == "a2")
        #expect(record.categoryId == "c2")
        #expect(record.eventId == nil)
        #expect(try store.transactionKeysReady())
    }

    @Test func deletedTransactionsAreLeftOutOfKeyReads() throws {
        let store = try Fixtures.store()
        try Fixtures.seed(
            store,
            [
                Fixtures.transaction("t1", account: "a1", category: "c1", eventId: "e1"),
                Fixtures.transaction("t2", account: "a1", category: "c1", eventId: "e1"),
            ])
        try #require(try store.record(.transaction, id: "t2")).deletedLocally = true
        try store.save()

        #expect(try store.transactionRecords(eventId: "e1").map(\.rowId) == ["t1"])
        #expect(try store.transactionCount(accountId: "a1") == 1)
        #expect(try store.transactionCount(categoryId: "c1") == 1)
    }

    @Test(.storeRecoverySupported) func storeThatCannotMigrateIsMovedAsideAndRecreated() throws {
        do {
            let schema = Schema([UnknownModel.self])
            let container = try ModelContainer(for: schema, configurations: ModelConfiguration(schema: schema, url: url))
            let context = ModelContext(container)
            context.insert(UnknownModel(name: "x"))
            try context.save()
        }

        let store = try LocalStore.openRecovering(at: url, now: Date(timeIntervalSince1970: 2_000))

        #expect(try store.records(.account, includeDeleted: true).isEmpty)
        try Fixtures.seed(store, [Fixtures.account("a1")])
        #expect(try store.records(.account).count == 1)
        #expect(try files().contains("test.store.unmigrated-2000"))
    }
}

@Model
final class UnknownModel {
    var name: String

    init(name: String) {
        self.name = name
    }
}
