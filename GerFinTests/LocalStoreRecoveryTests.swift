import Foundation
import SwiftData
import Testing
@testable import GerFin

@MainActor
struct LocalStoreRecoveryTests {
    let directory: URL
    let url: URL

    init() throws {
        directory = FileManager.default.temporaryDirectory.appending(path: "LocalStoreRecoveryTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        url = directory.appending(path: "test.store")
    }

    @Test func defaultLocationIsUnchanged() {
        let expected = URL.applicationSupportDirectory.appending(path: "default.store")
        #expect(LocalStore.configuration(url: nil).url.standardizedFileURL == expected.standardizedFileURL)
    }

    @Test func garbageStoreIsRecreatedEmpty() throws {
        try Data(repeating: 0xAB, count: 4096).write(to: url)

        let store = LocalStore.openRecovering(at: url)

        #expect(try store.records(.account, includeDeleted: true).isEmpty)
        try Fixtures.seed(store, [Fixtures.account("a1")])
        #expect(try store.records(.account).count == 1)
    }

    @Test func validStoreOpensWithDataIntact() throws {
        do {
            let store = try LocalStore(url: url)
            try Fixtures.seed(store, [Fixtures.account("a1")])
        }

        let reopened = LocalStore.openRecovering(at: url)

        #expect(try reopened.records(.account).map(\.rowId) == ["a1"])
    }

    @Test func shippedStoreMigratesWithoutRecovery() throws {
        do {
            let schema = Schema(versionedSchema: LocalStoreSchemaV1.self)
            let container = try ModelContainer(for: schema, configurations: ModelConfiguration(schema: schema, url: url))
            let context = ModelContext(container)
            let json = try StoredRow(Fixtures.account("a1")).json
            context.insert(LocalStoreSchemaV1.EntityRecord(table: SyncEntity.account.rawValue, rowId: "a1", json: json))
            context.insert(LocalStoreSchemaV1.PendingChange(seq: 1, target: ChangeTarget.account.rawValue, rowId: "a1",
                                                            kind: ChangeKind.update.rawValue, payload: Data("{}".utf8)))
            let state = LocalStoreSchemaV1.SyncState()
            state.cursor = 42
            context.insert(state)
            try context.save()
        }

        let store = LocalStore.openRecovering(at: url)

        #expect(try store.records(.account).map(\.rowId) == ["a1"])
        #expect(try store.record(.account, id: "a1")?.decoded(AccountDTO.self).id == "a1")
        let change = try #require(try store.changes().first)
        #expect(change.seq == 1)
        #expect(change.lastStatus == 0)
        let state = try store.state()
        #expect(state.cursor == 42)
        #expect(state.needsFullPull == false)
    }
}
