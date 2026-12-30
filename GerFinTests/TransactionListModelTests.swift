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
}
