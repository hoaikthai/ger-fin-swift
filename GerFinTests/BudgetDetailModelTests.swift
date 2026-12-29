import Foundation
import Testing

@testable import GerFin

@MainActor
struct BudgetDetailModelTests {
    let store: LocalStore

    init() throws {
        store = try Fixtures.store()
    }

    private func model(_ seriesId: String, _ rows: [any SyncDTO]) throws -> BudgetDetailModel {
        try Fixtures.seed(store, rows)
        let model = BudgetDetailModel(
            reader: LocalReader(store: store), seriesId: seriesId,
            now: { Fixtures.date("2026-10-09T10:00:00Z") })
        model.load()
        return model
    }

    @Test func loadsProgressAndForecast() throws {
        let model = try model(
            "series-b",
            [
                Fixtures.settings(),
                Fixtures.account(),
                Fixtures.category("food", name: "Food"),
                Fixtures.budget("b", amount: 1_000_000, categoryId: "food"),
                Fixtures.transaction("t1", amount: -400_000, category: "food", date: "2026-10-02T09:00:00Z"),
                Fixtures.transaction("t2", amount: -50_000, category: "food", date: "2026-10-09T09:00:00Z"),
                Fixtures.transaction("t3", amount: -70_000, category: "other", date: "2026-10-03T09:00:00Z"),
            ])

        #expect(model.name == "Food")
        #expect(model.series?.id == "series-b")
        #expect(model.progress?.spent == 450_000)
        #expect(model.progress?.total == 1_000_000)
        #expect(model.forecast?.actual.count == 9)
        #expect(model.forecast?.actual.last?.amount == 450_000)
        #expect(model.forecast?.averagePerDay == 50_000)
        #expect(model.errorMessage == nil)
    }

    @Test func overallBudgetUsesOverallName() throws {
        let model = try model("series-o", [Fixtures.settings(), Fixtures.account(), Fixtures.budget("o")])

        #expect(model.name == String(localized: "budgets.overall"))
        #expect(model.progress?.spent == 0)
    }

    @Test func showsLatestPeriodOfSeries() throws {
        let model = try model(
            "s",
            [
                Fixtures.settings(),
                Fixtures.account(),
                Fixtures.budget("old", start: "2026-09-01T00:00:00Z", end: "2026-09-30T00:00:00Z", seriesId: "s"),
                Fixtures.budget("new", amount: 2_000_000, seriesId: "s"),
            ])

        #expect(model.series?.latest.id == "new")
        #expect(model.progress?.total == 2_000_000)
    }

    @Test func unknownSeriesSetsNotFound() throws {
        let model = try model("missing", [Fixtures.budget("b")])

        #expect(model.series == nil)
        #expect(model.progress == nil)
        #expect(model.forecast == nil)
        #expect(model.errorMessage == String(localized: "budgets.error.notFound"))
    }

    @Test func approximateWhenCurrencyCannotConvert() throws {
        let model = try model(
            "series-b",
            [
                Fixtures.settings(),
                Fixtures.account("acc-x", currency: "XYZ"),
                Fixtures.budget("b"),
                Fixtures.transaction("t", account: "acc-x", date: "2026-10-02T09:00:00Z"),
            ])

        #expect(model.progress?.isApproximate == true)
    }
}
