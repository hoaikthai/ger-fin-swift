import Foundation
import Testing

@testable import GerFin

@MainActor
struct RecurringRepositoryTests {
    let store: LocalStore
    let repository: RecurringRepository
    let transactions: TransactionRepository
    let today = Fixtures.date("2026-12-23T09:00:00Z")

    init() throws {
        store = try Fixtures.store()
        let writer = ChangeWriter(store: store)
        var counter = 0
        let makeId = {
            counter += 1
            return "id-\(counter)"
        }
        repository = RecurringRepository(store: store, writer: writer, makeId: makeId)
        transactions = TransactionRepository(store: store, writer: writer, makeId: makeId)
    }

    private func stored(_ id: String) throws -> RecurringTransactionDTO {
        try #require(try store.record(.recurringTransaction, id: id)).decoded(RecurringTransactionDTO.self)
    }

    private func keys(_ payload: JSONValue) -> Set<String> {
        guard case .object(let object) = payload else { return [] }
        return Set(object.keys)
    }

    private func new(start: String = "2026-11-23T12:00:00Z", end: Date? = nil) -> NewRecurring {
        NewRecurring(
            type: .expense, amount: 500, description: "Rent", categoryId: "cat-1", accountId: "acc-1",
            frequency: .monthly, startDate: Fixtures.date(start), endDate: end)
    }

    private func seedSynced(_ template: RecurringTransactionDTO) throws {
        try Fixtures.seed(store, [template])
    }

    private func synced(
        frequency: String = "monthly", next: String? = "2026-12-01T12:00:00Z", end: String? = nil,
        active: Bool = true
    ) -> RecurringTransactionDTO {
        RecurringTransactionDTO(
            id: "r", type: .expense, amount: 500, description: "Rent", categoryId: "cat-1",
            accountId: "acc-1", frequency: frequency, startDate: Fixtures.date("2026-10-01T12:00:00Z"),
            endDate: end.map(Fixtures.date), nextDueDate: next.map(Fixtures.date), isActive: active)
    }

    @Test func createSendsExcludedFlag() throws {
        var excluded = new()
        excluded.isExcludedFromReports = true
        let flagged = try repository.create(excluded, today: today)
        let plain = try repository.create(new(), today: today)

        #expect(try stored(flagged.id).isExcludedFromReports)
        #expect(!(try stored(plain.id).isExcludedFromReports))
        let changes = try store.changes()
        #expect(try changes[0].payloadValue()["isExcludedFromReports"] == .bool(true))
        #expect(try changes[1].payloadValue()["isExcludedFromReports"] == .bool(false))
    }

    @Test func updateSendsOnlyChangedExcludedFlag() throws {
        try seedSynced(synced())

        try repository.update("r", .init(isExcludedFromReports: true))

        #expect(try stored("r").isExcludedFromReports)
        #expect(try store.changes().count == 1)
        #expect(try store.changes()[0].payloadValue()["isExcludedFromReports"] == .bool(true))
        #expect(try store.changes()[0].payloadValue()["amount"] == nil)
    }

    @Test func updateWithoutExcludedFlagOmitsIt() throws {
        try seedSynced(synced())

        try repository.update("r", .init(amount: 600))

        #expect(try store.changes()[0].payloadValue()["isExcludedFromReports"] == nil)
    }

    @Test func createQueuesBody() throws {
        let row = try repository.create(new(), today: today)

        #expect(try stored(row.id).nextDueDate == Fixtures.date("2026-12-23T12:00:00Z"))
        let body = try #require(try store.changes().first).payloadValue()
        #expect(
            keys(body) == [
                "type", "amount", "description", "categoryId", "accountId", "frequency", "startDate",
                "nextDueDate", "id", "clientModifiedAt", "isExcludedFromReports",
            ])
        #expect(body["frequency"] == .string("monthly"))
        #expect(body["nextDueDate"] == .date(Fixtures.date("2026-12-23T12:00:00Z")))
    }

    @Test func createWithEndDateSendsIt() throws {
        let end = Fixtures.date("2027-06-01T12:00:00Z")
        try repository.create(new(end: end), today: today)

        let body = try #require(try store.changes().first).payloadValue()
        #expect(body["endDate"] == .date(end))
    }

    @Test func updateSendsOnlyEditedFields() throws {
        try seedSynced(synced())

        try repository.update("r", .init(amount: 700))

        #expect(try stored("r").amount == 700)
        let body = try #require(try store.changes().first).payloadValue()
        #expect(keys(body) == ["amount", "clientModifiedAt"])
    }

    @Test func updateNeverMergesIntoCreate() throws {
        let row = try repository.create(new(), today: today)

        try repository.update(row.id, .init(amount: 700))

        let changes = try store.changes()
        #expect(changes.map(\.changeKind) == [.create, .update])
        #expect(keys(try changes[1].payloadValue()) == ["amount", "clientModifiedAt"])
    }

    @Test func clearEndDateSendsFlagAndNull() throws {
        try seedSynced(synced(end: "2027-01-01T12:00:00Z"))

        try repository.update("r", .init(endDate: .clear))

        #expect(try stored("r").endDate == nil)
        let body = try #require(try store.changes().first).payloadValue()
        #expect(body["clearEndDate"] == .bool(true))
        #expect(body["endDate"] == JSONValue.null)
    }

    @Test func setEndDateSendsDateAndFalseFlag() throws {
        try seedSynced(synced())
        let end = Fixtures.date("2027-02-01T12:00:00Z")

        try repository.update("r", .init(endDate: .set(end)))

        #expect(try stored("r").endDate == end)
        let body = try #require(try store.changes().first).payloadValue()
        #expect(body["endDate"] == .date(end))
        #expect(body["clearEndDate"] == .bool(false))
    }

    @Test func frequencyChangeRecomputesLocalNextDue() throws {
        try seedSynced(synced(next: "2026-12-01T12:00:00Z"))

        try repository.update("r", .init(frequency: .weekly))

        let expected = RecurrenceSchedule.firstOccurrence(
            onOrAfter: Fixtures.date("2026-12-01T12:00:00Z"),
            start: Fixtures.date("2026-10-01T12:00:00Z"),
            frequency: .weekly)
        #expect(try stored("r").nextDueDate == expected)
        let body = try #require(try store.changes().first).payloadValue()
        #expect(keys(body) == ["frequency", "clientModifiedAt"])
    }

    @Test func resumeSetsLocalNextDue() throws {
        try seedSynced(synced(next: "2026-11-01T12:00:00Z", active: false))

        try repository.setActive("r", true, today: today)

        let row = try stored("r")
        #expect(row.isActive)
        #expect(row.nextDueDate == Fixtures.date("2027-01-01T12:00:00Z"))
        let body = try #require(try store.changes().first).payloadValue()
        #expect(keys(body) == ["isActive", "clientModifiedAt"])
    }

    @Test func resumeKeepsFutureNextDue() throws {
        try seedSynced(synced(next: "2027-02-01T12:00:00Z", active: false))

        try repository.setActive("r", true, today: today)

        #expect(try stored("r").nextDueDate == Fixtures.date("2027-02-01T12:00:00Z"))
    }

    @Test func resumeAfterMissedDatesMovesForwardToToday() throws {
        try seedSynced(synced(frequency: "daily", next: "2026-12-01T12:00:00Z", active: false))

        try repository.setActive("r", true, today: Fixtures.date("2026-12-23T12:00:00Z"))

        #expect(try stored("r").nextDueDate == Fixtures.date("2026-12-23T12:00:00Z"))
    }

    @Test func resumeAfterEndThrowsEnded() throws {
        try seedSynced(synced(end: "2026-12-15T12:00:00Z", active: false))

        #expect(throws: RecurringRepository.RepositoryError.ended) {
            try repository.setActive("r", true, today: today)
        }
        #expect(try store.changes().isEmpty)
    }

    @Test func pauseQueuesInactive() throws {
        try seedSynced(synced())

        try repository.setActive("r", false, today: today)

        #expect(try stored("r").isActive == false)
    }

    @Test func updateMissingThrowsNotFound() throws {
        #expect(throws: RecurringRepository.RepositoryError.notFound) {
            try repository.update("nope", .init(amount: 1))
        }
    }

    @Test func deleteUnsentTemplateUnlinksUnsentTransaction() throws {
        let template = try repository.create(new(), today: today)
        let transaction = try transactions.create(
            type: .expense, amount: -500, description: "Rent", categoryId: "cat-1",
            accountId: "acc-1", date: today, recurringTransactionId: template.id)

        try repository.delete(template.id)

        #expect(try store.record(.recurringTransaction, id: template.id) == nil)
        let changes = try store.changes()
        #expect(changes.count == 1)
        let body = try #require(changes.first).payloadValue()
        #expect(body["recurringTransactionId"] == JSONValue.null)
        let row = try #require(try store.record(.transaction, id: transaction.id)).decoded(TransactionDTO.self)
        #expect(row.recurringTransactionId == nil)
    }

    @Test func deleteSyncedTemplateKeepsUnsentLinkedTransaction() throws {
        try seedSynced(synced())
        let transaction = try transactions.create(
            type: .expense, amount: -500, description: "Rent", categoryId: "cat-1",
            accountId: "acc-1", date: today, recurringTransactionId: "r")

        try repository.delete("r")

        let row = try #require(try store.record(.transaction, id: transaction.id)).decoded(TransactionDTO.self)
        #expect(row.recurringTransactionId == "r")
        #expect(try store.changes().map(\.changeKind) == [.create, .delete])
    }

    @Test func deleteSyncedTemplateQueuesDelete() throws {
        try seedSynced(synced())

        try repository.delete("r")

        #expect(try store.changes().map(\.changeKind) == [.delete])
    }
}
