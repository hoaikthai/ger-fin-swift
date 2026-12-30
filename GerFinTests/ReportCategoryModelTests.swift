import Foundation
import Testing

@testable import GerFin

@MainActor
struct ReportCategoryModelTests {
    let store: LocalStore
    let reader: LocalReader
    let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        calendar.firstWeekday = 2
        return calendar
    }()
    let now = Fixtures.date("2026-12-20T12:00:00Z")

    init() throws {
        store = try Fixtures.store()
        reader = LocalReader(store: store)
        try Fixtures.seed(
            store,
            [
                Fixtures.settings(),
                Fixtures.account("acc-1"),
                Fixtures.category("food", name: "Food"),
                Fixtures.transaction("a", amount: -100, category: "food", date: "2026-12-02T09:00:00Z"),
                Fixtures.transaction("b", amount: -300, category: "food", date: "2026-12-04T09:00:00Z"),
                Fixtures.transaction("old", amount: -50, category: "food", date: "2026-02-04T09:00:00Z"),
            ])
    }

    private func makeSelection(key: String = "food") -> ReportSelection {
        ReportSelection(
            key: key, period: .current(.month, now: now, calendar: calendar), type: .expense,
            groupsSubcategories: true, trendSize: .short)
    }

    @Test func categoryModelLoadsDetailAndItems() throws {
        let model = ReportCategoryModel(
            reader: reader, selection: makeSelection(), now: { now }, calendar: calendar)

        model.load()

        let detail = try #require(model.detail)
        #expect(detail.row.total == 400)
        #expect(detail.count == 2)
        #expect(detail.all.map(\.id) == ["b", "a"])
        #expect(Set(model.items.keys) == ["a", "b"])
        #expect(model.items["a"]?.categoryName == "Food")
        #expect(model.baseCurrency == "VND")
        #expect(model.errorMessage == nil)
    }

    @Test func monthTrendReachesTwelveMonths() throws {
        let model = ReportCategoryModel(
            reader: reader, selection: makeSelection(), now: { now }, calendar: calendar)

        model.load()

        let detail = try #require(model.detail)
        #expect(detail.trend.bars.count == 12)
        #expect(detail.trend.bars[1].total == 50)
    }

    @Test func unknownKeyLeavesNoDetail() {
        let model = ReportCategoryModel(
            reader: reader, selection: makeSelection(key: "gone"), now: { now }, calendar: calendar)

        model.load()

        #expect(model.detail == nil)
        #expect(model.items.isEmpty)
    }

    @Test func revisionChangeReloads() throws {
        let model = ReportCategoryModel(
            reader: reader, selection: makeSelection(), now: { now }, calendar: calendar)
        model.load()

        try Fixtures.seed(
            store, [Fixtures.transaction("c", amount: -25, category: "food", date: "2026-12-06T09:00:00Z")])
        model.revisionChanged()

        #expect(model.detail?.count == 3)
        #expect(model.selection == makeSelection())
    }

    @Test func emptyAfterLastTransactionRemoved() throws {
        try Fixtures.seed(
            store,
            [
                Fixtures.category("misc", name: "Misc"),
                Fixtures.transaction("only", amount: -10, category: "misc", date: "2026-12-03T09:00:00Z"),
            ])
        let model = ReportCategoryModel(
            reader: reader, selection: makeSelection(key: "misc"), now: { now }, calendar: calendar)
        model.load()
        #expect(model.detail != nil)

        let revision = model.revision
        try Fixtures.seed(
            store, [Fixtures.transaction("only", amount: -10, category: "misc", date: "2026-02-03T09:00:00Z")])
        #expect(model.revision != revision)
        model.revisionChanged()

        #expect(model.detail == nil)
        #expect(model.isLoaded)
        #expect(model.errorMessage == nil)
    }
}
