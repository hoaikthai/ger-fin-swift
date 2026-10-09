import Foundation
import Testing
@testable import GerFin

@MainActor
struct LocalStoreTests {
    @Test func savesAndFindsRecordsByTableAndId() throws {
        let store = try Fixtures.store()
        try Fixtures.seed(store, [Fixtures.account("a1"), Fixtures.transaction("t1"), Fixtures.category("a1")])

        let account = try #require(try store.record(.account, id: "a1"))
        #expect(account.entity == .account)
        #expect(try account.decoded(AccountDTO.self).id == "a1")
        #expect(account.serverJSON == account.json)
        #expect(try store.record(.category, id: "a1") != nil)
        #expect(try store.record(.account, id: "missing") == nil)
        #expect(try store.records(.transaction).count == 1)
    }

    @Test func recordsExcludeLocallyDeletedUnlessAsked() throws {
        let store = try Fixtures.store()
        try Fixtures.seed(store, [Fixtures.account("a1"), Fixtures.account("a2")])
        try #require(try store.record(.account, id: "a2")).deletedLocally = true
        try store.save()

        #expect(try store.records(.account).map(\.rowId) == ["a1"])
        #expect(try store.records(.account, includeDeleted: true).count == 2)
    }

    @Test func transactionRangeIsHalfOpenAndNewestFirst() throws {
        let store = try Fixtures.store()
        try Fixtures.seed(store, [
            Fixtures.transaction("sep", date: "2026-09-30T23:59:59Z"),
            Fixtures.transaction("oct1", date: "2026-10-01T00:00:00Z"),
            Fixtures.transaction("oct9", date: "2026-10-09T10:00:00Z"),
            Fixtures.transaction("nov", date: "2026-11-01T00:00:00Z"),
        ])

        let ids = try store.transactionRecords(from: Fixtures.date("2026-10-01T00:00:00Z"),
                                               to: Fixtures.date("2026-11-01T00:00:00Z")).map(\.rowId)
        #expect(ids == ["oct9", "oct1"])
        #expect(try store.latestTransactionRecords(limit: 2).map(\.rowId) == ["nov", "oct9"])
    }

    @Test func changeSequenceIncrementsAndChangesSortBySeq() throws {
        let store = try Fixtures.store()
        let first = try store.nextChangeSeq()
        let second = try store.nextChangeSeq()
        #expect(second == first + 1)

        store.context.insert(try PendingChange(seq: second, target: .transaction, rowId: "t1", kind: .update,
                                               payload: .object([:]), createdAt: .now))
        store.context.insert(try PendingChange(seq: first, target: .transaction, rowId: "t1", kind: .create,
                                               payload: .object(["id": .string("t1")]), createdAt: .now))
        try store.save()

        #expect(try store.changes().map(\.seq) == [first, second])
        #expect(try store.changes(forRow: "t1").first?.changeKind == .create)
        #expect(try store.hasChanges(forRow: "t1"))
        #expect(try store.hasChanges(forRow: "t2") == false)
        #expect(try store.change(seq: second)?.changeKind == .update)
    }

    @Test func transferChangeCoversBothLegs() throws {
        let store = try Fixtures.store()
        store.context.insert(try PendingChange(seq: 1, target: .transfer, rowId: "src", kind: .create,
                                               payload: .object(["id": .string("src"), "relatedId": .string("dst")]),
                                               createdAt: .now))
        try store.save()

        #expect(try store.changes(forRow: "dst").count == 1)
        #expect(try store.changes().first?.rowIds == ["src", "dst"])
    }

    @Test func pendingChangeStateHelpers() throws {
        let change = try PendingChange(seq: 1, target: .account, rowId: "a1", kind: .update,
                                       payload: .object(["name": .string("x")]), createdAt: .now)
        #expect(change.isUnsent)
        #expect(change.changeStatus == .queued)
        change.attempts = 1
        #expect(change.isUnsent == false)
        change.changeStatus = .failed
        #expect(change.status == "failed")
        try change.setPayload(.object(["name": .string("y")]))
        #expect(try change.payloadValue()["name"] == .string("y"))
    }

    @Test func ratesRoundTrip() throws {
        let store = try Fixtures.store()
        #expect(try store.rates().isEmpty)
        try store.setRates(["VND": 25_000, "EUR": 0.9])
        try store.save()
        #expect(try store.rates() == ["VND": 25_000, "EUR": 0.9])
    }

    @Test func saveBumpsRevisionAndWipeClearsEverything() throws {
        let store = try Fixtures.store()
        let before = store.revision
        try Fixtures.seed(store, [Fixtures.account("a1")])
        #expect(store.revision > before)
        try store.state().ownerUserId = "u1"
        store.context.insert(try PendingChange(seq: 1, target: .account, rowId: "a1", kind: .update,
                                               payload: .object([:]), createdAt: .now))
        try store.save()

        try store.wipe()

        #expect(try store.records(.account, includeDeleted: true).isEmpty)
        #expect(try store.changes().isEmpty)
        #expect(try store.state().ownerUserId == nil)
        #expect(try store.state().cursor == 0)
    }
}
