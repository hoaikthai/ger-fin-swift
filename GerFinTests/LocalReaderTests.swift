import Foundation
import Testing

@testable import GerFin

@MainActor
struct LocalReaderTests {
    let store: LocalStore
    let writer: ChangeWriter
    let reader: LocalReader

    init() throws {
        store = try Fixtures.store()
        writer = ChangeWriter(store: store)
        reader = LocalReader(store: store)
    }

    @Test func readsDecodedRowsExcludingDeleted() throws {
        try Fixtures.seed(store, [Fixtures.account("a1"), Fixtures.account("a2"), Fixtures.settings(baseCurrency: "USD")])
        try writer.delete(.account, id: "a2")

        #expect(try reader.all(AccountDTO.self).map(\.id) == ["a1"])
        #expect(try reader.settings()?.baseCurrency == "USD")
    }

    @Test func appCalendarUsesStoredFirstWeekday() throws {
        var phone = Calendar(identifier: .gregorian)
        phone.firstWeekday = 3
        #expect(reader.appCalendar(phone: phone).firstWeekday == 3)

        try Fixtures.seed(store, [Fixtures.settings(firstWeekday: 2)])
        #expect(reader.appCalendar(phone: phone).firstWeekday == 2)
    }

    @Test func categoryUsageCountsEveryKind() throws {
        try Fixtures.seed(
            store,
            [
                Fixtures.category("c"), Fixtures.category("child", parentId: "c"),
                Fixtures.transaction("t", category: "c"), Fixtures.recurring("r", category: "c"),
                Fixtures.budget("b", categoryId: "c"),
            ])

        let usage = try reader.categoryUsage(categoryId: "c")

        #expect(usage == CategoryUsage(transactions: 1, recurring: 1, budgets: 1, children: 1))
        #expect(usage.isInUse)
    }

    @Test func categoryUsageIgnoresOtherCategories() throws {
        try Fixtures.seed(
            store,
            [
                Fixtures.category("c"), Fixtures.category("other"),
                Fixtures.transaction("t", category: "other"), Fixtures.recurring("r", category: "other"),
                Fixtures.budget("b", categoryId: "other"), Fixtures.category("child", parentId: "other"),
            ])

        let usage = try reader.categoryUsage(categoryId: "c")

        #expect(usage == CategoryUsage())
        #expect(!usage.isInUse)
    }

    @Test func hiddenCategoryIdsEmptyWithoutSettings() throws {
        #expect(try reader.hiddenCategoryIds().isEmpty)
        try Fixtures.seed(store, [Fixtures.settings(hiddenCategoryIds: ["c1"])])
        #expect(try reader.hiddenCategoryIds() == ["c1"])
    }

    @Test func transactionsInRangeAndLatest() throws {
        try Fixtures.seed(
            store,
            [
                Fixtures.transaction("old", date: "2026-08-01T00:00:00Z"),
                Fixtures.transaction("new", date: "2026-10-08T00:00:00Z"),
            ])

        #expect(try reader.transactions(from: Fixtures.date("2026-10-01T00:00:00Z"), to: .distantFuture).map(\.id) == ["new"])
        #expect(try reader.latestTransactions(limit: 5).map(\.id) == ["new", "old"])
    }

    @Test func transactionByIdSkipsLocallyDeleted() throws {
        try Fixtures.seed(store, [Fixtures.transaction("t1"), Fixtures.transaction("t2")])
        try ChangeWriter(store: store).delete(.transaction, id: "t2")
        #expect(try reader.transaction(id: "t1")?.id == "t1")
        #expect(try reader.transaction(id: "t2") == nil)
        #expect(try reader.transaction(id: "missing") == nil)
    }

    @Test func pendingEffectsCarryCurrentAndBase() throws {
        let synced = Fixtures.transaction("t1", amount: -100)
        try Fixtures.seed(store, [synced])
        var edited = synced
        edited.amount = -300
        try writer.update(edited, changes: .object(["amount": .number(-300)]))
        try writer.create(Fixtures.transaction("t2", amount: -50), body: .object([:]))
        try Fixtures.seed(store, [Fixtures.transaction("t3", amount: -10)])
        try writer.delete(.transaction, id: "t3")

        let effects = try reader.pendingEffects().sorted { ($0.current?.id ?? $0.base?.id ?? "") < ($1.current?.id ?? $1.base?.id ?? "") }
        #expect(effects.count == 3)
        #expect(effects[0].current?.amount == -300)
        #expect(effects[0].base?.amount == -100)
        #expect(effects[1].current?.id == "t2")
        #expect(effects[1].base == nil)
        #expect(effects[2].current == nil)
        #expect(effects[2].base?.id == "t3")
    }

    @Test func rowStatusesMarkPendingTransferLegsAndFailedRows() throws {
        try writer.createTransfer(
            source: Fixtures.transaction("src", amount: -1, relatedId: "dst"),
            destination: Fixtures.transaction("dst", amount: 1, relatedId: "src"),
            body: .object([:]))
        try writer.create(Fixtures.transaction("bad"), body: .object([:]))
        try #require(try store.changes(forRow: "bad").first).changeStatus = .failed
        try store.save()

        let statuses = try reader.rowStatuses()
        #expect(statuses["src"] == .pending)
        #expect(statuses["dst"] == .pending)
        #expect(statuses["bad"] == .failed)
    }

    @Test func failedChangesCarryTitleAndMessage() throws {
        try writer.create(Fixtures.transaction("t1", description: "Coffee"), body: .object([:]))
        let change = try #require(try store.changes().first)
        change.changeStatus = .failed
        change.lastError = "Category not found"
        change.lastStatus = 422
        try store.save()

        #expect(
            try reader.failedChanges() == [
                FailedChange(
                    id: change.seq, title: "Coffee", message: "The server rejected this request",
                    detail: "Category not found")
            ])
    }

    @Test func localTextWithoutStatusShowsAsMainLineWithoutDetail() throws {
        try writer.create(Fixtures.transaction("t1", description: "Coffee"), body: .object([:]))
        let change = try #require(try store.changes().first)
        change.changeStatus = .failed
        change.lastError = "Server said no"
        try store.save()

        #expect(
            try reader.failedChanges() == [
                FailedChange(id: change.seq, title: "Coffee", message: "Server said no", detail: nil)
            ])
    }

    @Test func blockedChangeShowsItsOwnMessageWithoutDetail() throws {
        try writer.create(Fixtures.transaction("t1", description: "Coffee"), body: .object([:]))
        let change = try #require(try store.changes().first)
        change.changeStatus = .failed
        change.lastError = SyncEngine.blockedMessage
        try store.save()

        #expect(
            try reader.failedChanges() == [
                FailedChange(id: change.seq, title: "Coffee", message: SyncEngine.blockedMessage, detail: nil)
            ])
    }

    @Test func failedDebtEntryWithoutDescriptionShowsDefaultTitle() throws {
        try Fixtures.seed(store, [Fixtures.person("p-1", name: "Anna")])
        try writer.create(Fixtures.debtEntry("d-1", person: "p-1", kind: .lent), body: .object([:]))
        try writer.create(Fixtures.debtEntry("d-2", person: "p-gone", kind: .collected), body: .object([:]))
        for change in try store.changes() {
            change.changeStatus = .failed
            change.lastError = "Server said no"
        }
        try store.save()

        #expect(
            try reader.failedChanges().map(\.title) == [
                DebtRepository.defaultDescription(kind: .lent, personName: "Anna"),
                DebtRepository.defaultDescription(kind: .collected, personName: ""),
            ])
    }

    @Test func accountCountsIncludePendingCreates() throws {
        try Fixtures.seed(
            store,
            [
                Fixtures.account("a"), Fixtures.transaction("t1", account: "a"),
                Fixtures.recurring("r1", account: "a"),
            ])
        let repository = TransactionRepository(store: store, writer: writer)
        let date = Fixtures.date("2026-10-09T12:00:00Z")
        try repository.create(
            type: .expense, amount: -1, description: "x", categoryId: "cat-1",
            accountId: "a", date: date)
        try repository.create(
            type: .expense, amount: -1, description: "y", categoryId: "cat-1",
            accountId: "b", date: date)

        #expect(try reader.transactionCount(accountId: "a") == 2)
        #expect(try reader.recurringCount(accountId: "a") == 1)

        try repository.delete("t1")
        #expect(try reader.transactionCount(accountId: "a") == 1)
    }

    @Test func lastSyncedAtAndRates() throws {
        #expect(try reader.lastSyncedAt() == nil)
        try store.state().lastSyncedAt = Fixtures.date("2026-10-09T08:00:00Z")
        try store.setRates(["VND": 25_000])
        try store.save()
        #expect(try reader.lastSyncedAt() == Fixtures.date("2026-10-09T08:00:00Z"))
        #expect(try reader.rates() == ["VND": 25_000])
    }

    @Test func listReadsSkipUndecodableRecords() throws {
        try Fixtures.seed(
            store,
            [
                Fixtures.transaction("good", date: "2026-10-05T09:00:00Z"),
                Fixtures.transaction("bad", date: "2026-10-06T09:00:00Z"),
            ])
        let bad = try #require(try store.record(.transaction, id: "bad"))
        bad.replaceJSON(Data(#"{"id":"bad"}"#.utf8))
        bad.balancePending = true
        try store.save()

        #expect(try reader.all(TransactionDTO.self).map(\.id) == ["good"])
        #expect(
            try reader.transactions(
                from: Fixtures.date("2026-10-01T00:00:00Z"),
                to: Fixtures.date("2026-11-01T00:00:00Z")
            ).map(\.id) == ["good"])
        #expect(try reader.latestTransactions(limit: 5).map(\.id) == ["good"])
        #expect(try reader.pendingEffects().isEmpty)
        #expect(throws: DecodingError.self) { try reader.categoryUsage(categoryId: "cat-1") }
        #expect(throws: DecodingError.self) { try reader.transactionCount(accountId: "acc-1") }
    }

    @Test func eventsReturnsLiveEventsOnly() throws {
        try Fixtures.seed(store, [Fixtures.event("e1"), Fixtures.event("e2")])
        try writer.delete(.event, id: "e2")

        #expect(try reader.events().map(\.id) == ["e1"])
    }

    @Test func peopleReturnsLivePeopleOnly() throws {
        try Fixtures.seed(store, [Fixtures.person("p1"), Fixtures.person("p2", name: "Ben")])
        try writer.delete(.person, id: "p2")

        #expect(try reader.people().map(\.id) == ["p1"])
    }

    @Test func categoryRulesSkipsDeleted() throws {
        try Fixtures.seed(store, [Fixtures.categoryRule("r1"), Fixtures.categoryRule("r2", keyword: "GOJEK")])
        try writer.delete(.categoryRule, id: "r2")

        #expect(try reader.categoryRules().map(\.id) == ["r1"])
    }

    @Test func failedChangeTitleForRuleIsKeyword() throws {
        try writer.create(Fixtures.categoryRule("r1", keyword: "GRAB"), body: .object([:]))
        let change = try #require(try store.changes().first)
        change.changeStatus = .failed
        change.lastError = "Rejected"
        change.lastStatus = 422
        try store.save()

        #expect(try reader.failedChanges().map(\.title) == ["GRAB"])
    }

    @Test func debtEntriesAreNewestFirstAndFilterByPerson() throws {
        try Fixtures.seed(
            store,
            [
                Fixtures.debtEntry("old", person: "p1", date: "2026-10-01T09:00:00Z"),
                Fixtures.debtEntry("new", person: "p1", date: "2026-10-09T09:00:00Z"),
                Fixtures.debtEntry("other", person: "p2", date: "2026-10-05T09:00:00Z"),
            ])

        #expect(try reader.debtEntries().map(\.id) == ["new", "other", "old"])
        #expect(try reader.debtEntries(personId: "p1").map(\.id) == ["new", "old"])
    }

    @Test func debtEntryIsFoundByTransactionId() throws {
        try Fixtures.seed(
            store, [Fixtures.debtEntry("d1", transactionId: "t1"), Fixtures.debtEntry("d2", transactionId: nil)])

        #expect(try reader.debtEntry(transactionId: "t1")?.id == "d1")
        #expect(try reader.debtEntry(transactionId: "missing") == nil)
    }

    @Test func locallyDeletedDebtEntriesAreHidden() throws {
        try Fixtures.seed(store, [Fixtures.debtEntry("d1", transactionId: "t1"), Fixtures.debtEntry("d2")])
        try writer.delete(.debtEntry, id: "d1")

        #expect(try reader.debtEntries().map(\.id) == ["d2"])
        #expect(try reader.debtEntry(transactionId: "t1") == nil)
    }

    @Test func transactionsForEventReturnsOnlyLinkedRows() throws {
        try Fixtures.seed(
            store,
            [
                Fixtures.event("e1"), Fixtures.transaction("a", eventId: "e1"),
                Fixtures.transaction("b", eventId: "e2"), Fixtures.transaction("c"),
            ])

        #expect(try reader.transactions(eventId: "e1").map(\.id) == ["a"])
    }

    @Test func liveEventIdIsNilForMissingOrDeletedEvent() throws {
        let events = [Fixtures.event("e1")]

        #expect(reader.liveEventId(of: Fixtures.transaction(eventId: "e1"), events: events) == "e1")
        #expect(reader.liveEventId(of: Fixtures.transaction(eventId: "gone"), events: events) == nil)
        #expect(reader.liveEventId(of: Fixtures.transaction(), events: events) == nil)
    }
}
