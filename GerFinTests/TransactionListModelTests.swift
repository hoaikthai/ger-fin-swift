import Foundation
import Testing

@testable import GerFin

@MainActor
struct TransactionListModelTests {
    let store: LocalStore
    let repository: TransactionRepository
    let reader: LocalReader

    init() throws {
        store = try Fixtures.store()
        reader = LocalReader(store: store)
        var counter = 0
        repository = TransactionRepository(
            store: store, writer: ChangeWriter(store: store),
            makeId: {
                counter += 1
                return "new-\(counter)"
            })
        try Fixtures.seed(store, [Fixtures.account(), Fixtures.category()])
    }

    private func calendar(_ zone: String = "UTC") -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: zone)!
        return calendar
    }

    private func model(zone: String = "UTC") -> TransactionListModel {
        TransactionListModel(
            reader: reader, repository: repository,
            now: { Fixtures.date("2026-10-20T10:30:00Z") }, calendar: calendar(zone))
    }

    @Test func startsOnCurrentMonthAndCannotGoForward() {
        let model = model()
        #expect(model.month == Fixtures.date("2026-10-01T00:00:00Z"))
        #expect(!model.canGoForward)
        model.nextMonth()
        #expect(model.month == Fixtures.date("2026-10-01T00:00:00Z"))
    }

    @Test func groupsByDayNewestFirst() throws {
        try Fixtures.seed(
            store,
            [
                Fixtures.transaction("a", date: "2026-10-05T09:00:00Z"),
                Fixtures.transaction("b", date: "2026-10-05T18:00:00Z"),
                Fixtures.transaction("c", date: "2026-10-07T12:00:00Z"),
            ])
        let model = model()
        model.reload()

        #expect(model.sections.map(\.id) == [Fixtures.date("2026-10-07T00:00:00Z"), Fixtures.date("2026-10-05T00:00:00Z")])
        #expect(model.sections[1].items.map(\.id) == ["b", "a"])
    }

    @Test func previousMonthShowsItsRowsAndAllowsForward() throws {
        try Fixtures.seed(
            store,
            [
                Fixtures.transaction("a", date: "2026-10-05T09:00:00Z"),
                Fixtures.transaction("s", date: "2026-09-12T09:00:00Z"),
            ])
        let model = model()
        model.previousMonth()

        #expect(model.month == Fixtures.date("2026-09-01T00:00:00Z"))
        #expect(model.canGoForward)
        #expect(model.sections.flatMap(\.items).map(\.id) == ["s"])

        model.nextMonth()
        #expect(model.sections.flatMap(\.items).map(\.id) == ["a"])
    }

    @Test func monthBoundsUseCalendarTimeZone() throws {
        try Fixtures.seed(
            store,
            [
                Fixtures.transaction("sep", date: "2026-09-30T16:30:00Z"),
                Fixtures.transaction("oct", date: "2026-09-30T17:30:00Z"),
            ])
        let model = model(zone: "Asia/Ho_Chi_Minh")
        model.reload()
        #expect(model.sections.flatMap(\.items).map(\.id) == ["oct"])

        model.previousMonth()
        #expect(model.sections.flatMap(\.items).map(\.id) == ["sep"])
    }

    @Test func deleteRemovesRowAfterReload() throws {
        try Fixtures.seed(store, [Fixtures.transaction("a", date: "2026-10-05T09:00:00Z")])
        let model = model()
        model.reload()
        #expect(model.sections.count == 1)

        model.delete("a")

        #expect(model.sections.isEmpty)
        #expect(model.errorMessage == nil)
    }

    @Test func reloadsPickUpNewRows() throws {
        let model = model()
        model.reload()
        let before = model.revision

        try repository.create(
            type: .expense, amount: -10, description: "Tea", categoryId: "cat-1",
            accountId: "acc-1", date: Fixtures.date("2026-10-08T08:00:00Z"))

        #expect(model.revision != before)
        model.reload()
        #expect(model.sections.flatMap(\.items).count == 1)
    }

    @Test func showMonthLoadsThatMonth() throws {
        try Fixtures.seed(
            store,
            [
                Fixtures.transaction("a", date: "2026-10-05T09:00:00Z"),
                Fixtures.transaction("old", date: "2025-03-12T09:00:00Z"),
            ])
        let model = model()
        model.show(month: Fixtures.date("2025-03-17T00:00:00Z"))

        #expect(model.month == Fixtures.date("2025-03-01T00:00:00Z"))
        #expect(model.sections.flatMap(\.items).map(\.id) == ["old"])
        #expect(model.canGoForward)
    }

    @Test func showMonthClampsFutureToCurrent() {
        let model = model()
        model.show(month: Fixtures.date("2027-02-01T00:00:00Z"))

        #expect(model.month == Fixtures.date("2026-10-01T00:00:00Z"))
    }

    @Test func oldestMonthFollowsOldestTransaction() throws {
        let model = model()
        #expect(model.oldestMonth == Fixtures.date("2026-10-01T00:00:00Z"))

        try Fixtures.seed(
            store,
            [
                Fixtures.transaction("a", date: "2026-10-05T09:00:00Z"),
                Fixtures.transaction("old", date: "2025-03-12T09:00:00Z"),
            ])
        #expect(model.oldestMonth == Fixtures.date("2025-03-01T00:00:00Z"))
    }

    private func items(_ model: TransactionListModel) -> [TransactionItem] {
        model.sections.flatMap(\.items)
    }

    @Test func twoActiveAccountsShowSortedChipsAndBadges() throws {
        try Fixtures.seed(
            store,
            [
                Fixtures.account("b", icon: "💳"), Fixtures.account("a"),
                Fixtures.transaction("t1", account: "a"), Fixtures.transaction("t2", account: "b"),
            ])
        let model = model()
        model.reload()

        #expect(model.chips.map(\.id) == ["a", "acc-1", "b"])
        #expect(model.chips.last == AccountChip(id: "b", icon: "💳", name: "Account b"))
        #expect(model.selectedAccountId == nil)
        #expect(items(model).first { $0.id == "t1" }?.accountBadge == AccountBadge(icon: "🏦", name: "Account a"))
        #expect(items(model).first { $0.id == "t2" }?.accountBadge == AccountBadge(icon: "💳", name: "Account b"))
    }

    @Test func singleAccountHasNoChipsAndNoBadges() throws {
        try Fixtures.seed(store, [Fixtures.transaction("t1")])
        let model = model()
        model.reload()

        #expect(model.chips.isEmpty)
        #expect(items(model).allSatisfy { $0.accountBadge == nil })
    }

    @Test func archivedAccountKeepsBadgesWithoutChips() throws {
        try Fixtures.seed(
            store, [Fixtures.account("old", isActive: false), Fixtures.transaction("t1", account: "old")])
        let model = model()
        model.reload()

        #expect(model.chips.isEmpty)
        #expect(items(model).first?.accountBadge == AccountBadge(icon: "🏦", name: "Account old"))
    }

    @Test func selectingAccountFiltersItemsDropsBadgesAndShowsBalance() throws {
        try Fixtures.seed(
            store,
            [
                Fixtures.account("b", currency: "USD", balance: 250),
                Fixtures.transaction("t1", account: "acc-1"), Fixtures.transaction("t2", account: "b"),
            ])
        let model = model()
        model.reload()
        #expect(model.selectedBalance == nil)

        model.select(account: "b")

        #expect(items(model).map(\.id) == ["t2"])
        #expect(items(model).allSatisfy { $0.accountBadge == nil })
        #expect(model.selectedAccountId == "b")
        #expect(model.selectedBalance == AccountBalance(amount: 250, currency: "USD"))

        model.select(account: nil)
        #expect(items(model).count == 2)
        #expect(model.selectedBalance == nil)
    }

    @Test func transferLegsCarryBothAccountBadges() throws {
        try Fixtures.seed(
            store,
            [
                Fixtures.account("b"),
                Fixtures.transaction("out", amount: -100, account: "acc-1", relatedId: "in"),
                Fixtures.transaction("in", amount: 100, account: "b", relatedId: "out"),
            ])
        let model = model()
        model.reload()

        let badges = Dictionary(uniqueKeysWithValues: items(model).map { ($0.id, $0.accountBadge?.name) })
        #expect(badges == ["out": "Account acc-1", "in": "Account b"])
    }

    @Test func monthChangeKeepsSelectionAndArchivingResetsToAll() throws {
        try Fixtures.seed(
            store,
            [
                Fixtures.account("b"), Fixtures.transaction("t1", account: "b", date: "2026-09-12T09:00:00Z"),
                Fixtures.transaction("t2", account: "acc-1", date: "2026-09-13T09:00:00Z"),
            ])
        let model = model()
        model.select(account: "b")
        model.previousMonth()
        #expect(model.selectedAccountId == "b")
        #expect(items(model).map(\.id) == ["t1"])

        let accounts = AccountRepository(store: store, writer: ChangeWriter(store: store), makeId: { "x" })
        try accounts.update("b", .init(isActive: false))
        model.reload()

        #expect(model.selectedAccountId == nil)
        #expect(model.chips.isEmpty)
        #expect(Set(items(model).map(\.id)) == ["t1", "t2"])
    }

    @Test func deletingSelectedAccountResetsToAllWithRemainingItems() throws {
        try Fixtures.seed(
            store,
            [
                Fixtures.account("b"), Fixtures.account("c"),
                Fixtures.transaction("t1", account: "b"), Fixtures.transaction("t2", account: "acc-1"),
                Fixtures.transaction("t3", account: "c"),
            ])
        let model = model()
        model.select(account: "b")
        #expect(items(model).map(\.id) == ["t1"])

        let accounts = AccountRepository(store: store, writer: ChangeWriter(store: store), makeId: { "x" })
        try accounts.delete("b")
        model.reload()

        #expect(model.selectedAccountId == nil)
        #expect(model.selectedBalance == nil)
        #expect(model.chips.map(\.id) == ["acc-1", "c"])
        #expect(Set(items(model).map(\.id)).isSuperset(of: ["t2", "t3"]))
    }

    @Test func transactionWithMissingAccountGetsNoBadge() throws {
        try Fixtures.seed(
            store,
            [
                Fixtures.account("b"), Fixtures.transaction("t1", account: "b"),
                Fixtures.transaction("ghost", account: "gone"),
            ])
        let model = model()
        model.reload()

        let badges = Dictionary(uniqueKeysWithValues: items(model).map { ($0.id, $0.accountBadge?.name) })
        #expect(badges["t1"] == "Account b")
        #expect(badges["ghost"] == .some(nil))
    }

    @Test func selectedBalanceIncludesPendingEffects() throws {
        try Fixtures.seed(store, [Fixtures.account("b", balance: 1_000_000)])
        let model = model()
        model.select(account: "b")
        #expect(model.selectedBalance?.amount == 1_000_000)

        try repository.create(
            type: .expense, amount: -50_000, description: "Lunch", categoryId: "cat-1",
            accountId: "b", date: Fixtures.date("2026-10-10T09:00:00Z"))
        model.reload()

        #expect(model.selectedBalance?.amount == 950_000)
    }
}
