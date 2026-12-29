import Foundation
import Testing

@testable import GerFin

@MainActor
struct EventRepositoryTests {
    let store: LocalStore
    let repository: EventRepository

    init() throws {
        store = try Fixtures.store()
        let writer = ChangeWriter(store: store)
        repository = EventRepository(
            store: store, writer: writer, transactions: TransactionRepository(store: store, writer: writer),
            makeId: { "ev-new" })
    }

    private func stored(_ id: String) throws -> EventDTO {
        try #require(try store.record(.event, id: id)).decoded(EventDTO.self)
    }

    private func keys(_ payload: JSONValue) -> Set<String> {
        guard case .object(let object) = payload else { return [] }
        return Set(object.keys)
    }

    @Test func createTrimsNameAndSendsDates() throws {
        let start = Fixtures.date("2026-12-01T00:00:00Z")
        let end = Fixtures.date("2026-12-10T00:00:00Z")

        let row = try repository.create(name: "  Trip  ", startDate: start, endDate: end, isArchived: false, icon: "\u{1F3D6}\u{FE0F}")

        #expect(row.id == "ev-new")
        #expect(try stored("ev-new").name == "Trip")
        #expect(try stored("ev-new").icon == "\u{1F3D6}\u{FE0F}")
        let body = try #require(try store.changes().first).payloadValue()
        #expect(keys(body) == ["id", "name", "startDate", "endDate", "isArchived", "icon", "clientModifiedAt"])
        #expect(body["name"] == .string("Trip"))
        #expect(body["startDate"] == .date(start))
        #expect(body["icon"] == .string("\u{1F3D6}\u{FE0F}"))
    }

    @Test func createWithoutDatesOmitsThem() throws {
        try repository.create(name: "Trip", startDate: nil, endDate: nil, isArchived: true, icon: "\u{1F5D3}\u{FE0F}")

        let body = try #require(try store.changes().first).payloadValue()
        #expect(keys(body) == ["id", "name", "isArchived", "icon", "clientModifiedAt"])
        #expect(body["isArchived"] == .bool(true))
    }

    @Test func updateSendsIconOnlyWhenItChanges() throws {
        try Fixtures.seed(store, [Fixtures.event("e1", icon: "\u{1F5D3}\u{FE0F}")])

        try repository.update("e1", EventRepository.Edit(icon: "\u{1F5D3}\u{FE0F}"))
        #expect(try store.changes().isEmpty)

        try repository.update("e1", EventRepository.Edit(icon: "\u{1F3D6}\u{FE0F}"))
        #expect(try stored("e1").icon == "\u{1F3D6}\u{FE0F}")
        let body = try #require(try store.changes().first).payloadValue()
        #expect(keys(body) == ["icon", "clientModifiedAt"])
        #expect(body["icon"] == .string("\u{1F3D6}\u{FE0F}"))
    }

    @Test func updateSendsOnlyChangedFields() throws {
        try Fixtures.seed(store, [Fixtures.event("e1", name: "Old")])

        try repository.update("e1", EventRepository.Edit(name: " New ", isArchived: true))

        let saved = try stored("e1")
        #expect(saved.name == "New")
        #expect(saved.isArchived)
        let body = try #require(try store.changes().first).payloadValue()
        #expect(keys(body) == ["name", "isArchived", "clientModifiedAt"])
    }

    @Test func updateSetDatesSendsBoth() throws {
        try Fixtures.seed(store, [Fixtures.event("e1")])
        let start = Fixtures.date("2026-12-01T00:00:00Z")
        let end = Fixtures.date("2026-12-05T00:00:00Z")

        try repository.update("e1", EventRepository.Edit(dates: .set(start: start, end: end)))

        #expect(try stored("e1").startDate == start)
        let body = try #require(try store.changes().first).payloadValue()
        #expect(keys(body) == ["startDate", "endDate", "clearDates", "clientModifiedAt"])
        #expect(body["clearDates"] == .bool(false))
    }

    @Test func updateClearDatesSendsOnlyClearFlag() throws {
        try Fixtures.seed(
            store, [Fixtures.event("e1", start: "2026-12-01T00:00:00Z", end: "2026-12-05T00:00:00Z")])

        try repository.update("e1", EventRepository.Edit(dates: .clear))

        let saved = try stored("e1")
        #expect(saved.startDate == nil && saved.endDate == nil)
        let body = try #require(try store.changes().first).payloadValue()
        #expect(keys(body) == ["startDate", "endDate", "clearDates", "clientModifiedAt"])
        #expect(body["clearDates"] == .bool(true))
        #expect(body["startDate"] == .null && body["endDate"] == .null)
    }

    @Test func setThenClearDatesBeforeSyncMergesIntoNeutralClear() throws {
        try Fixtures.seed(store, [Fixtures.event("e1")])
        let start = Fixtures.date("2026-12-01T00:00:00Z")
        try repository.update("e1", EventRepository.Edit(dates: .set(start: start, end: start)))
        try repository.update("e1", EventRepository.Edit(dates: .clear))

        #expect(try store.changes().count == 1)
        let body = try #require(try store.changes().first).payloadValue()
        #expect(body["clearDates"] == .bool(true))
        #expect(body["startDate"] == .null && body["endDate"] == .null)
    }

    @Test func deleteEventLinkedToUnsentTransactionCreateNullsEventIdInCreate() throws {
        let writer = ChangeWriter(store: store)
        let transactions = TransactionRepository(store: store, writer: writer, makeId: { "tx-new" })
        let events = EventRepository(store: store, writer: writer, transactions: transactions, makeId: { "ev-new" })
        try events.create(name: "Trip", startDate: nil, endDate: nil, isArchived: false, icon: "\u{1F5D3}\u{FE0F}")
        try transactions.create(
            type: .expense, amount: -1, description: "a", categoryId: "c", accountId: "a",
            date: Fixtures.date("2026-12-02T00:00:00Z"), eventId: "ev-new")

        try events.delete("ev-new")

        let changes = try store.changes()
        #expect(changes.count == 1)
        #expect(changes[0].changeKind == .create)
        let body = try changes[0].payloadValue()
        #expect(body["eventId"] == .null)
        #expect(body["clearEventId"] == .bool(true))
    }

    @Test func deleteUnsentEventUsedByUnsentTransferDropsItFromTheTransfer() throws {
        try Fixtures.seed(
            store,
            [
                Fixtures.category("out", name: TransactionRepository.outgoingTransferCategory, type: "expense", isDefault: true),
                Fixtures.category("in", name: TransactionRepository.incomingTransferCategory, type: "income", isDefault: true),
            ])
        let writer = ChangeWriter(store: store)
        let transactions = TransactionRepository(store: store, writer: writer)
        let events = EventRepository(store: store, writer: writer, transactions: transactions, makeId: { "ev-new" })
        try events.create(name: "Trip", startDate: nil, endDate: nil, isArchived: false, icon: "\u{1F5D3}\u{FE0F}")
        let legs = try transactions.transfer(
            from: "acc-1", to: "acc-2", amount: 100, description: "Move",
            date: Fixtures.date("2026-12-02T00:00:00Z"), eventId: "ev-new")

        try events.delete("ev-new")

        let changes = try store.changes()
        #expect(changes.count == 1)
        #expect(changes.first?.changeTarget == .transfer)
        let body = try #require(changes.first).payloadValue()
        #expect(body["eventId"] == nil)
        #expect(body["relatedId"] == .string(legs.destination.id))
        for id in [legs.source.id, legs.destination.id] {
            let row = try #require(try store.record(.transaction, id: id)).decoded(TransactionDTO.self)
            #expect(row.eventId == nil)
        }
        #expect(try store.record(.event, id: "ev-new") == nil)
    }

    @Test func updateWithoutChangesQueuesNothing() throws {
        try Fixtures.seed(store, [Fixtures.event("e1")])
        try repository.update("e1", EventRepository.Edit())
        #expect(try store.changes().isEmpty)
    }

    @Test func updateMissingThrows() {
        #expect(throws: EventRepository.RepositoryError.notFound) {
            try repository.update("nope", EventRepository.Edit(name: "x"))
        }
    }

    @Test func deleteQueuesDeleteAndUnlinksLiveTransactions() throws {
        try Fixtures.seed(
            store,
            [
                Fixtures.event("e1"), Fixtures.transaction("a", eventId: "e1"),
                Fixtures.transaction("b", eventId: "e1"), Fixtures.transaction("c", eventId: "e2"),
                Fixtures.transaction("d"),
            ])

        try repository.delete("e1")

        #expect(try store.record(.event, id: "e1")?.deletedLocally == true)
        for id in ["a", "b"] {
            let row = try #require(try store.record(.transaction, id: id)).decoded(TransactionDTO.self)
            #expect(row.eventId == nil)
        }
        let untouched = try #require(try store.record(.transaction, id: "c")).decoded(TransactionDTO.self)
        #expect(untouched.eventId == "e2")
        let changes = try store.changes()
        #expect(changes.filter { $0.changeKind == .delete }.count == 1)
        let clears = try changes.filter { $0.changeKind == .update }.map { try $0.payloadValue() }
        #expect(clears.count == 2)
        #expect(clears.allSatisfy { $0["clearEventId"] == .bool(true) })
    }

    @Test func deleteMissingThrows() {
        #expect(throws: EventRepository.RepositoryError.notFound) {
            try repository.delete("nope")
        }
    }
}
