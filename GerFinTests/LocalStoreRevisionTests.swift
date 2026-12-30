import Foundation
import Testing

@testable import GerFin

@MainActor
struct LocalStoreRevisionTests {
    @Test func balancePendingRecordsReturnOnlyPendingTransactions() throws {
        let store = try Fixtures.store()
        try Fixtures.seed(
            store,
            [Fixtures.account("a1"), Fixtures.transaction("t1"), Fixtures.transaction("t2"), Fixtures.transaction("t3")])
        try #require(try store.record(.transaction, id: "t2")).balancePending = true
        let deleted = try #require(try store.record(.transaction, id: "t3"))
        deleted.balancePending = true
        deleted.deletedLocally = true
        try store.save()

        #expect(try store.balancePendingRecords().map(\.rowId) == ["t2", "t3"])
    }

    @Test func syncBookkeepingSavesKeepTheRevision() throws {
        let store = try Fixtures.store()
        try Fixtures.seed(store, [Fixtures.account("a1")])
        let before = store.revision

        let state = try store.state()
        state.cursor = 42
        state.lastSyncedAt = Fixtures.date("2026-10-09T12:00:00Z")
        state.needsFullPull = false
        try store.save()
        try store.save()

        #expect(store.revision == before)
    }

    @Test func recordChangesBumpTheRevision() throws {
        let store = try Fixtures.store()
        try Fixtures.seed(store, [Fixtures.account("a1")])
        let before = store.revision

        try #require(try store.record(.account, id: "a1")).deletedLocally = true
        try store.save()

        #expect(store.revision == before + 1)
    }

    @Test func onlyChangedRatesBumpTheRevision() throws {
        let store = try Fixtures.store()
        let start = store.revision

        try store.setRates([:])
        try store.save()
        #expect(store.revision == start)

        try store.setRates(["EUR": 0.9])
        try store.save()
        #expect(store.revision == start + 1)

        try store.setRates(["EUR": 0.9])
        try store.save()
        #expect(store.revision == start + 1)

        try store.setRates(["EUR": 0.92])
        try store.save()
        #expect(store.revision == start + 2)
    }

    @Test func wipeBumpsTheRevision() throws {
        let store = try Fixtures.store()
        try Fixtures.seed(store, [Fixtures.account("a1")])
        let before = store.revision

        try store.wipe()

        #expect(store.revision == before + 1)
    }

    @Test func syncWithNothingNewKeepsTheRevision() async throws {
        let api = StubAPIClient()
        let store = try Fixtures.store()
        try Fixtures.seed(store, [Fixtures.account("a1")])
        api.setReply(.json(SyncEnginePushTests.emptyFeed), for: "sync/changes")
        api.setReply(.json("[]"), for: "currencies/rates")
        let engine = SyncEngine(
            store: store, api: api, network: FixedNetworkMonitor(isOnline: true), defaults: Fixtures.syncDefaults(),
            sleep: { _ in throw CancellationError() })
        let before = store.revision

        await engine.syncNow()
        await engine.syncNow()

        #expect(store.revision == before)
        #expect(engine.status.lastSyncedAt != nil)
    }
}
