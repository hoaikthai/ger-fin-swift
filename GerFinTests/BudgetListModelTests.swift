import Foundation
import Testing

@testable import GerFin

@MainActor
struct BudgetListModelTests {
    let store: LocalStore
    let model: BudgetListModel

    init() throws {
        store = try Fixtures.store()
        model = BudgetListModel(reader: LocalReader(store: store), now: { Fixtures.date("2026-10-09T00:00:00Z") })
    }

    private func names(_ kind: BudgetSectionKind) -> [String] {
        model.sections.first { $0.kind == kind }?.rows.map(\.name) ?? []
    }

    @Test func groupsIntoSections() throws {
        try Fixtures.seed(
            store,
            [
                Fixtures.category("food", name: "Food"),
                Fixtures.category("travel", name: "Travel"),
                Fixtures.category("gym", name: "Gym"),
                Fixtures.budget("overall"),
                Fixtures.budget("b-food", categoryId: "food"),
                Fixtures.budget(
                    "b-travel", periodType: "custom", start: "2026-10-01T00:00:00Z",
                    end: "2026-12-31T00:00:00Z", categoryId: "travel", isRepeating: false),
                Fixtures.budget(
                    "b-gym", periodType: "yearly", start: "2026-01-01T00:00:00Z",
                    end: "2026-12-31T00:00:00Z", categoryId: "gym"),
                Fixtures.budget(
                    "b-old", periodType: "custom", start: "2026-08-01T00:00:00Z",
                    end: "2026-08-31T00:00:00Z", categoryId: "food", isRepeating: false),
            ])

        model.load()

        #expect(model.sections.map(\.kind) == [.overall, .monthly, .yearly, .custom, .ended])
        #expect(names(.overall) == ["Overall"])
        #expect(names(.monthly) == ["Food"])
        #expect(names(.yearly) == ["Gym"])
        #expect(names(.custom) == ["Travel"])
        #expect(names(.ended) == ["Food"])
        #expect(model.isEmpty == false)
    }

    @Test func categoryRowsSortedByName() throws {
        try Fixtures.seed(
            store,
            [
                Fixtures.category("a", name: "Zoo"),
                Fixtures.category("b", name: "Food"),
                Fixtures.budget("1", categoryId: "a"),
                Fixtures.budget("2", categoryId: "b"),
            ])

        model.load()

        #expect(names(.monthly) == ["Food", "Zoo"])
    }

    @Test func endedNewestFirst() throws {
        try Fixtures.seed(
            store,
            [
                Fixtures.budget("old", start: "2026-06-01T00:00:00Z", end: "2026-06-30T00:00:00Z", isRepeating: false),
                Fixtures.budget("new", start: "2026-08-01T00:00:00Z", end: "2026-08-31T00:00:00Z", isRepeating: false),
                Fixtures.budget("mid", start: "2026-07-01T00:00:00Z", end: "2026-07-31T00:00:00Z", isRepeating: false),
            ])

        model.load()

        #expect(model.sections.first { $0.kind == .ended }?.rows.map(\.series.latest.id) == ["new", "mid", "old"])
    }

    @Test func renewingStaysInItsSection() throws {
        try Fixtures.seed(
            store,
            [
                Fixtures.budget("a", start: "2026-09-01T00:00:00Z", end: "2026-09-30T00:00:00Z")
            ])

        model.load()

        #expect(model.sections.map(\.kind) == [.overall])
        #expect(model.sections.first?.rows.first?.series.status == .renewing)
        #expect(model.sections.first?.rows.first?.progress == nil)
    }

    @Test func currentRowHasProgress() throws {
        try Fixtures.seed(
            store,
            [
                Fixtures.account(),
                Fixtures.budget("a", amount: 1_000),
                Fixtures.transaction("t", amount: -400, date: "2026-10-05T00:00:00Z"),
                Fixtures.settings(),
            ])

        model.load()

        let progress = try #require(model.sections.first?.rows.first?.progress)
        #expect(progress.spent == 400)
        #expect(progress.left == 600)
    }

    @Test func missingCategoryName() throws {
        try Fixtures.seed(store, [Fixtures.budget("a", categoryId: "gone")])

        model.load()

        #expect(names(.monthly) == [String(localized: "dashboard.spending.uncategorized")])
    }

    @Test func emptyWhenNoBudgets() {
        model.load()

        #expect(model.sections.isEmpty)
        #expect(model.isEmpty)
    }

    @Test func deletedLocallyLeftOut() throws {
        try Fixtures.seed(store, [Fixtures.budget("a"), Fixtures.budget("b", seriesId: "s-b")])
        let repository = BudgetRepository(store: store, writer: ChangeWriter(store: store))
        try repository.delete(seriesId: "series-a")

        model.load()

        #expect(model.sections.flatMap(\.rows).map(\.series.latest.id) == ["b"])
    }

    @Test func rowProgressCarriesUpcomingFromTemplates() throws {
        try Fixtures.seed(
            store,
            [
                Fixtures.account("acc-1"),
                Fixtures.budget("overall"),
                RecurringTransactionDTO(
                    id: "r", type: .expense, amount: 100_000, description: "Rent", categoryId: "cat-1",
                    accountId: "acc-1", frequency: "weekly",
                    startDate: Fixtures.date("2026-10-01T12:00:00Z"),
                    nextDueDate: Fixtures.date("2026-10-10T12:00:00Z")),
            ])

        model.load()

        let progress = try #require(model.sections.first?.rows.first?.progress)
        #expect(progress.upcoming == 400_000)
    }
}
