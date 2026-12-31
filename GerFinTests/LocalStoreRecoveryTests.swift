import Foundation
import SwiftData
import Testing

@testable import GerFin

@MainActor
final class LocalStoreRecoveryTests {
    let directory: URL
    let url: URL

    init() throws {
        directory = FileManager.default.temporaryDirectory.appending(path: "LocalStoreRecoveryTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        url = directory.appending(path: "test.store")
    }

    deinit {
        try? FileManager.default.setAttributes([.posixPermissions: 0o644], ofItemAtPath: url.path(percentEncoded: false))
        try? FileManager.default.removeItem(at: directory)
    }

    private func files() throws -> [String] {
        try FileManager.default.contentsOfDirectory(atPath: directory.path(percentEncoded: false)).sorted()
    }

    @Test func defaultLocationIsUnchanged() {
        let expected = URL.applicationSupportDirectory.appending(path: "default.store")
        #expect(LocalStore.configuration(url: nil).url.standardizedFileURL == expected.standardizedFileURL)
    }

    @Test(.storeRecoverySupported) func garbageStoreIsMovedAsideAndRecreatedEmpty() throws {
        try Data(repeating: 0xAB, count: 4096).write(to: url)
        try Data("wal".utf8).write(to: URL(filePath: url.path(percentEncoded: false) + "-wal"))

        let store = try LocalStore.openRecovering(at: url, now: Date(timeIntervalSince1970: 1_000))

        #expect(try store.records(.account, includeDeleted: true).isEmpty)
        try Fixtures.seed(store, [Fixtures.account("a1")])
        #expect(try store.records(.account).count == 1)
        let names = try files()
        #expect(names.contains("test.store.corrupt-1000"))
        #expect(names.contains("test.store-wal.corrupt-1000"))
        let moved = try Data(contentsOf: directory.appending(path: "test.store.corrupt-1000"))
        #expect(moved == Data(repeating: 0xAB, count: 4096))
    }

    @Test func unreadableStoreThrowsAndIsLeftInPlace() throws {
        try Data(repeating: 0xAB, count: 4096).write(to: url)
        try FileManager.default.setAttributes([.posixPermissions: 0o000], ofItemAtPath: url.path(percentEncoded: false))

        #expect(throws: (any Error).self) { try LocalStore.openRecovering(at: self.url) }

        #expect(try files() == ["test.store"])
    }

    @Test func validStoreOpensWithDataIntact() throws {
        do {
            let store = try LocalStore(url: url)
            try Fixtures.seed(store, [Fixtures.account("a1")])
        }

        let reopened = try LocalStore.openRecovering(at: url)

        #expect(try reopened.records(.account).map(\.rowId) == ["a1"])
        #expect(try files().allSatisfy { !$0.contains(".corrupt-") })
    }

    @Test func shippedStoreMigratesWithoutRecovery() throws {
        do {
            let schema = Schema(versionedSchema: LocalStoreSchemaV1.self)
            let container = try ModelContainer(for: schema, configurations: ModelConfiguration(schema: schema, url: url))
            let context = ModelContext(container)
            let json = try StoredRow(Fixtures.account("a1")).json
            context.insert(LocalStoreSchemaV1.EntityRecord(table: SyncEntity.account.rawValue, rowId: "a1", json: json))
            context.insert(
                LocalStoreSchemaV1.PendingChange(
                    seq: 1, target: ChangeTarget.account.rawValue, rowId: "a1",
                    kind: ChangeKind.update.rawValue, payload: Data("{}".utf8)))
            let state = LocalStoreSchemaV1.SyncState()
            state.cursor = 42
            context.insert(state)
            try context.save()
        }

        let store = try LocalStore.openRecovering(at: url)

        #expect(try store.records(.account).map(\.rowId) == ["a1"])
        #expect(try store.record(.account, id: "a1")?.decoded(AccountDTO.self).id == "a1")
        let change = try #require(try store.changes().first)
        #expect(change.seq == 1)
        #expect(change.lastStatus == 0)
        let state = try store.state()
        #expect(state.cursor == 42)
        #expect(state.needsFullPull == false)
        #expect(try files().allSatisfy { !$0.contains(".corrupt-") })
    }

    @Test func unversionedShippedStoreMigratesWithoutRecovery() throws {
        do {
            let schema = Schema([
                LocalStoreSchemaV1.EntityRecord.self, LocalStoreSchemaV1.PendingChange.self,
                LocalStoreSchemaV1.SyncState.self,
            ])
            #expect(schema.entities.map(\.name).sorted() == ["EntityRecord", "PendingChange", "SyncState"])
            let container = try ModelContainer(for: schema, configurations: ModelConfiguration(schema: schema, url: url))
            let context = ModelContext(container)
            let json = try StoredRow(Fixtures.account("a1")).json
            context.insert(LocalStoreSchemaV1.EntityRecord(table: SyncEntity.account.rawValue, rowId: "a1", json: json))
            context.insert(
                LocalStoreSchemaV1.PendingChange(
                    seq: 7, target: ChangeTarget.account.rawValue, rowId: "a1",
                    kind: ChangeKind.update.rawValue, payload: Data("{}".utf8)))
            let state = LocalStoreSchemaV1.SyncState()
            state.cursor = 99
            state.nextChangeSeq = 8
            context.insert(state)
            try context.save()
        }

        let store = try LocalStore.openRecovering(at: url)

        #expect(try store.records(.account).map(\.rowId) == ["a1"])
        #expect(try store.record(.account, id: "a1")?.decoded(AccountDTO.self).id == "a1")
        let changes = try store.changes()
        #expect(changes.count == 1)
        let change = try #require(changes.first)
        #expect(change.seq == 7)
        #expect(change.rowId == "a1")
        #expect(change.lastStatus == 0)
        let state = try store.state()
        #expect(state.cursor == 99)
        #expect(state.nextChangeSeq == 8)
        #expect(state.needsFullPull == false)
        #expect(try files().allSatisfy { !$0.contains(".corrupt-") })
    }
}
