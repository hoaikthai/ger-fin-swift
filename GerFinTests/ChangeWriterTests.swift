import Foundation
import Testing

@testable import GerFin

@MainActor
struct ChangeWriterTests {
    let store: LocalStore
    let writer: ChangeWriter
    let stamp: Date

    init() throws {
        let fixed = Fixtures.date("2026-10-09T10:00:00Z")
        stamp = fixed
        store = try Fixtures.store()
        writer = ChangeWriter(store: store, now: { fixed })
    }

    private func body(_ change: PendingChange?) throws -> JSONValue {
        try #require(change).payloadValue()
    }

    private func createLunch(id: String = "t1") throws -> TransactionDTO {
        let row = Fixtures.transaction(id)
        try writer.create(row, body: .object(["description": .string(row.description), "amount": .money(row.amount)]))
        return row
    }

    @Test func failedWriteLeavesNoUnsavedChanges() throws {
        _ = try createLunch()
        try #require(try store.changes().first).payload = Data("not json".utf8)
        try store.save()
        var writes = 0
        writer.onWrite = { writes += 1 }
        var edited = Fixtures.transaction("t1")
        edited.description = "Dinner"

        #expect(throws: (any Error).self) {
            try writer.update(edited, changes: .object(["description": .string("Dinner")]))
        }

        #expect(!store.context.hasChanges)
        #expect(try store.record(.transaction, id: "t1")?.decoded(TransactionDTO.self).description == "Lunch")
        #expect(writes == 0)
    }

    @Test func createSavesRecordAndQueuesCreateWithIdAndStamp() throws {
        var writes = 0
        writer.onWrite = { writes += 1 }

        _ = try createLunch()

        let record = try #require(try store.record(.transaction, id: "t1"))
        #expect(record.serverJSON == nil)
        #expect(record.balancePending)
        #expect(record.balanceBase == nil)
        #expect(try record.decoded(TransactionDTO.self).clientModifiedAt == stamp)
        let change = try #require(try store.changes().first)
        #expect(change.changeKind == .create)
        #expect(change.changeTarget == .transaction)
        #expect(try change.payloadValue()["id"] == .string("t1"))
        #expect(try change.payloadValue()["clientModifiedAt"] == .date(stamp))
        #expect(try change.payloadValue()["description"] == .string("Lunch"))
        #expect(writes == 1)
    }

    @Test func updateMergesIntoUnsentCreate() throws {
        var row = try createLunch()
        row.description = "Dinner"

        try writer.update(row, changes: .object(["description": .string("Dinner")]))

        let changes = try store.changes()
        #expect(changes.count == 1)
        #expect(try body(changes.first)["description"] == .string("Dinner"))
        #expect(try body(changes.first)["id"] == .string("t1"))
        #expect(try #require(try store.record(.transaction, id: "t1")).decoded(TransactionDTO.self).description == "Dinner")
    }

    @Test func updateAfterSentCreateIsSeparate() throws {
        var row = try createLunch()
        try #require(try store.changes().first).attempts = 1
        try store.save()
        row.description = "Dinner"

        try writer.update(row, changes: .object(["description": .string("Dinner")]))

        let changes = try store.changes()
        #expect(changes.map(\.changeKind) == [.create, .update])
        #expect(try body(changes.first)["description"] == .string("Lunch"))
        #expect(try body(changes.last)["description"] == .string("Dinner"))
    }

    @Test func updateKeptOutOfUnsentCreateQueuesSeparateUpdateThatLaterEditsMergeInto() throws {
        var row = try createLunch()
        row.description = "Dinner"

        try writer.update(row, changes: .object(["description": .string("Dinner")]), mergesIntoCreate: false)
        row.amount = -1
        try writer.update(row, changes: .object(["amount": .number(-1)]), mergesIntoCreate: false)

        let changes = try store.changes()
        #expect(changes.map(\.changeKind) == [.create, .update])
        #expect(try body(changes.first)["description"] == .string("Lunch"))
        #expect(
            try body(changes.last)
                == .object([
                    "description": .string("Dinner"), "amount": .number(-1),
                    "clientModifiedAt": .date(stamp),
                ]))
    }

    @Test func consecutiveUnsentUpdatesMerge() throws {
        let synced = Fixtures.transaction("t1")
        try Fixtures.seed(store, [synced])
        var row = synced
        row.description = "A"
        try writer.update(row, changes: .object(["description": .string("A")]))
        row.amount = -1
        try writer.update(row, changes: .object(["amount": .number(-1)]))

        let changes = try store.changes()
        #expect(changes.count == 1)
        #expect(
            try body(changes.first)
                == .object([
                    "description": .string("A"), "amount": .number(-1),
                    "clientModifiedAt": .date(stamp),
                ]))
    }

    @Test func requeuedUpdateMovesMergedChangeToEndOfQueue() throws {
        try Fixtures.seed(store, [Fixtures.settings()])
        var settings = Fixtures.settings(hiddenCategoryIds: ["c1"])
        try writer.update(
            settings, changes: .object(["hiddenCategoryIds": .array([.string("c1")])]),
            requeuesAtEnd: true)
        _ = try createLunch()
        settings.hiddenCategoryIds = ["c1", "c2"]

        try writer.update(
            settings, changes: .object(["hiddenCategoryIds": .array([.string("c1"), .string("c2")])]),
            requeuesAtEnd: true)

        let changes = try store.changes()
        #expect(changes.map(\.changeTarget) == [.transaction, .userSettings])
        #expect(changes[0].seq < changes[1].seq)
        #expect(
            try body(changes.last)
                == .object([
                    "hiddenCategoryIds": .array([.string("c1"), .string("c2")]),
                    "clientModifiedAt": .date(stamp),
                ]))
    }

    @Test func requeuedUpdateDoesNotMergeIntoSentChange() throws {
        try Fixtures.seed(store, [Fixtures.settings()])
        let settings = Fixtures.settings(hiddenCategoryIds: ["c1"])
        try writer.update(
            settings, changes: .object(["hiddenCategoryIds": .array([.string("c1")])]),
            requeuesAtEnd: true)
        try #require(try store.changes().first).attempts = 1
        try store.save()

        try writer.update(settings, changes: .object(["baseCurrency": .string("USD")]), requeuesAtEnd: true)

        let changes = try store.changes()
        #expect(changes.count == 2)
        #expect(try body(changes.first)["hiddenCategoryIds"] == .array([.string("c1")]))
        #expect(try body(changes.last) == .object(["baseCurrency": .string("USD"), "clientModifiedAt": .date(stamp)]))
    }

    @Test func updateOfSyncedRecordCapturesBalanceBaseOnce() throws {
        let synced = Fixtures.transaction("t1")
        try Fixtures.seed(store, [synced])
        let original = try #require(try store.record(.transaction, id: "t1")).json
        var row = synced
        row.amount = -2
        try writer.update(row, changes: .object(["amount": .number(-2)]))
        row.amount = -3
        try writer.update(row, changes: .object(["amount": .number(-3)]))

        let record = try #require(try store.record(.transaction, id: "t1"))
        #expect(record.balancePending)
        #expect(record.balanceBase == original)
    }

    @Test func updateOfMissingRowThrows() throws {
        #expect(throws: ChangeWriterError.notFound) {
            try writer.update(Fixtures.transaction("nope"), changes: .object([:]))
        }
    }

    @Test func failedChangeIsNotMergedInto() throws {
        let synced = Fixtures.account("a1")
        try Fixtures.seed(store, [synced])
        var row = synced
        row.name = "A"
        try writer.update(row, changes: .object(["name": .string("A")]))
        try #require(try store.changes().first).changeStatus = .failed
        try store.save()
        row.name = "B"
        try writer.update(row, changes: .object(["name": .string("B")]))

        #expect(try store.changes().count == 2)
    }

    @Test func deletingUnsentCreateLeavesNothing() throws {
        _ = try createLunch()

        try writer.delete(.transaction, id: "t1")

        #expect(try store.record(.transaction, id: "t1") == nil)
        #expect(try store.changes().isEmpty)
    }

    @Test func deletingSentCreateQueuesDelete() throws {
        _ = try createLunch()
        try #require(try store.changes().first).attempts = 1
        try store.save()

        try writer.delete(.transaction, id: "t1")

        #expect(try store.changes().map(\.changeKind) == [.create, .delete])
        #expect(try #require(try store.record(.transaction, id: "t1")).deletedLocally)
        #expect(try store.records(.transaction).isEmpty)
    }

    @Test func deletingSyncedRecordDropsUnsentUpdatesAndQueuesDelete() throws {
        let synced = Fixtures.transaction("t1")
        try Fixtures.seed(store, [synced])
        var row = synced
        row.description = "edit"
        try writer.update(row, changes: .object(["description": .string("edit")]))

        try writer.delete(.transaction, id: "t1")

        let changes = try store.changes()
        #expect(changes.map(\.changeKind) == [.delete])
        #expect(try body(changes.first) == .object([:]))
        let record = try #require(try store.record(.transaction, id: "t1"))
        #expect(record.deletedLocally)
        #expect(record.balancePending)
    }

    @Test func deletingTwiceIsANoOp() throws {
        try Fixtures.seed(store, [Fixtures.account("a1")])
        try writer.delete(.account, id: "a1")
        try writer.delete(.account, id: "a1")
        #expect(try store.changes().count == 1)
    }

    @Test func transferCreatesTwoLegsAndOneChange() throws {
        let source = Fixtures.transaction("src", amount: -100, relatedId: "dst")
        let destination = Fixtures.transaction("dst", amount: 100, account: "acc-2", relatedId: "src")

        try writer.createTransfer(
            source: source, destination: destination,
            body: .object(["amount": .number(100)]))

        #expect(try store.records(.transaction).count == 2)
        let change = try #require(try store.changes().first)
        #expect(try store.changes().count == 1)
        #expect(change.changeTarget == .transfer)
        #expect(try change.payloadValue()["relatedId"] == .string("dst"))
        #expect(try change.payloadValue()["id"] == .string("src"))
        #expect(try #require(try store.record(.transaction, id: "dst")).balancePending)
    }

    @Test func deletingUnsentTransferLegRemovesBothLegs() throws {
        try writer.createTransfer(
            source: Fixtures.transaction("src", amount: -100, relatedId: "dst"),
            destination: Fixtures.transaction("dst", amount: 100, relatedId: "src"),
            body: .object([:]))

        try writer.delete(.transaction, id: "dst")

        #expect(try store.records(.transaction, includeDeleted: true).isEmpty)
        #expect(try store.changes().isEmpty)
    }

    @Test func deletingSyncedTransferLegHidesBothAndQueuesOneDelete() throws {
        try Fixtures.seed(
            store,
            [
                Fixtures.transaction("src", amount: -100, relatedId: "dst"),
                Fixtures.transaction("dst", amount: 100, relatedId: "src"),
            ])

        try writer.delete(.transaction, id: "src")

        #expect(try store.records(.transaction).isEmpty)
        let changes = try store.changes()
        #expect(changes.count == 1)
        #expect(changes.first?.rowId == "src")
        #expect(changes.first?.changeKind == .delete)
    }

    @Test func updatingLegOfUnsentTransferQueuesSeparateUpdate() throws {
        let source = Fixtures.transaction("src", amount: -100, relatedId: "dst")
        try writer.createTransfer(
            source: source, destination: Fixtures.transaction("dst", amount: 100, relatedId: "src"),
            body: .object([:]))
        var edited = source
        edited.description = "Rent share"

        try writer.update(edited, changes: .object(["description": .string("Rent share")]))

        #expect(try store.changes().map(\.changeTarget) == [.transfer, .transaction])
    }

    @Test func retryRequeuesFailedChangesForTheRow() throws {
        try Fixtures.seed(store, [Fixtures.account("a1")])
        var row = Fixtures.account("a1")
        row.name = "x"
        try writer.update(row, changes: .object(["name": .string("x")]))
        let change = try #require(try store.changes().first)
        change.changeStatus = .failed
        change.attempts = 1
        change.lastError = "nope"
        change.lastStatus = 422
        try store.save()

        try writer.retry(seq: change.seq)
        #expect(change.lastStatus == 0)

        #expect(change.changeStatus == .queued)
        #expect(change.attempts == 0)
        #expect(change.lastError == nil)
    }

    @Test func discardRestoresServerVersion() throws {
        let synced = Fixtures.transaction("t1")
        try Fixtures.seed(store, [synced])
        var row = synced
        row.description = "edit"
        try writer.update(row, changes: .object(["description": .string("edit")]))
        let change = try #require(try store.changes().first)
        change.changeStatus = .failed
        try store.save()

        try writer.discard(seq: change.seq)

        let record = try #require(try store.record(.transaction, id: "t1"))
        #expect(try record.decoded(TransactionDTO.self).description == "Lunch")
        #expect(record.balancePending == false)
        #expect(try store.changes().isEmpty)
    }

    @Test func discardOfNeverConfirmedCreateRemovesRecord() throws {
        _ = try createLunch()
        let change = try #require(try store.changes().first)
        change.changeStatus = .failed
        try store.save()

        try writer.discard(seq: change.seq)

        #expect(try store.record(.transaction, id: "t1") == nil)
    }

    @Test func discardOfTransferLegDeleteRestoresBothLegs() throws {
        try Fixtures.seed(
            store,
            [
                Fixtures.transaction("src", amount: -100, relatedId: "dst"),
                Fixtures.transaction("dst", amount: 100, relatedId: "src"),
            ])
        try writer.delete(.transaction, id: "src")
        let change = try #require(try store.changes().first)
        change.changeStatus = .failed
        try store.save()

        try writer.discard(seq: change.seq)

        for id in ["src", "dst"] {
            let record = try #require(try store.record(.transaction, id: id))
            #expect(record.deletedLocally == false)
            #expect(record.balancePending == false)
        }
        #expect(try store.changes().isEmpty)
    }

    @Test func discardDropsEarlierChangesForTheSameRow() throws {
        let synced = Fixtures.transaction("t1")
        try Fixtures.seed(store, [synced])
        var row = synced
        row.description = "edit"
        try writer.update(row, changes: .object(["description": .string("edit")]))
        let update = try #require(try store.changes().first)
        update.attempts = 1
        update.changeStatus = .failed
        try store.save()
        try writer.delete(.transaction, id: "t1")
        let delete = try #require(try store.changes().last)
        delete.changeStatus = .failed
        try store.save()

        try writer.discard(seq: delete.seq)

        #expect(try store.changes().isEmpty)
        let record = try #require(try store.record(.transaction, id: "t1"))
        #expect(record.deletedLocally == false)
        #expect(try record.decoded(TransactionDTO.self).description == "Lunch")
    }

    @Test func discardAndRetryIgnoreNonFailedChanges() throws {
        try Fixtures.seed(store, [Fixtures.account("a1")])
        var row = Fixtures.account("a1")
        row.name = "x"
        try writer.update(row, changes: .object(["name": .string("x")]))
        let change = try #require(try store.changes().first)
        change.attempts = 1
        try store.save()

        try writer.discard(seq: change.seq)
        try writer.retry(seq: change.seq)

        #expect(try store.changes().count == 1)
        #expect(change.changeStatus == .queued)
        #expect(change.attempts == 1)
        #expect(try #require(try store.record(.account, id: "a1")).decoded(AccountDTO.self).name == "x")
    }

    @Test func batchSavesOnceAndFiresOnWriteOnce() throws {
        var writes = 0
        writer.onWrite = { writes += 1 }

        try writer.batch {
            _ = try createLunch(id: "t1")
            _ = try createLunch(id: "t2")
            #expect(writes == 0)
        }

        #expect(writes == 1)
        #expect(try store.record(.transaction, id: "t1") != nil)
        #expect(try store.record(.transaction, id: "t2") != nil)
        #expect(try store.changes().count == 2)
        #expect(!store.context.hasChanges)
    }

    @Test func batchRollsBackEverythingOnError() throws {
        var writes = 0
        writer.onWrite = { writes += 1 }

        #expect(throws: ChangeWriterError.notFound) {
            try writer.batch {
                _ = try createLunch()
                throw ChangeWriterError.notFound
            }
        }

        #expect(try store.record(.transaction, id: "t1") == nil)
        #expect(try store.changes().isEmpty)
        #expect(writes == 0)
    }

    @Test func nestedBatchJoinsTheOuterOne() throws {
        var writes = 0
        writer.onWrite = { writes += 1 }

        #expect(throws: ChangeWriterError.notFound) {
            try writer.batch {
                try writer.batch { _ = try createLunch(id: "t1") }
                #expect(writes == 0)
                throw ChangeWriterError.notFound
            }
        }

        #expect(try store.record(.transaction, id: "t1") == nil)
        #expect(writes == 0)
    }
}
