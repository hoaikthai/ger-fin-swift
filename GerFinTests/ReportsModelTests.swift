import Foundation
import Testing

@testable import GerFin

@MainActor
struct ReportsModelTests {
    let store: LocalStore
    let reader: LocalReader
    let defaults: UserDefaults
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
        defaults = UserDefaults(suiteName: "ReportsModelTests.\(UUID().uuidString)")!
        try Fixtures.seed(
            store,
            [
                Fixtures.settings(),
                Fixtures.account("acc-1"),
                Fixtures.category("food", name: "Food"),
                Fixtures.category("salary", name: "Salary", type: "income"),
                Fixtures.transaction("a", amount: -100, category: "food", date: "2026-12-02T09:00:00Z"),
                Fixtures.transaction("b", amount: -40, category: "food", date: "2026-11-02T09:00:00Z"),
                Fixtures.transaction("c", amount: 900, category: "salary", date: "2026-12-03T09:00:00Z"),
            ])
    }

    private func makeModel(defaults: UserDefaults? = nil) -> ReportsModel {
        ReportsModel(reader: reader, defaults: defaults ?? self.defaults, now: { now }, calendar: calendar)
    }

    @Test func startsOnCurrentMonthExpenses() {
        let model = makeModel()

        model.load()

        #expect(model.period == .current(.month, now: now, calendar: calendar))
        #expect(model.type == .expense)
        #expect(model.trendSize == .short)
        #expect(model.groupsSubcategories)
        #expect(model.overview?.total == 100)
        #expect(model.baseCurrency == "VND")
        #expect(model.errorMessage == nil)
    }

    @Test func selectingQuarterResetsTrendSize() {
        let model = makeModel()
        model.trendSize = .long

        model.select(.current(.quarter, now: now, calendar: calendar))

        #expect(model.period.kind == .quarter)
        #expect(model.trendSize == .short)
        #expect(model.overview?.total == 140)
    }

    @Test func selectingTheSameKindKeepsTrendSize() {
        let model = makeModel()
        model.trendSize = .long

        model.showPrevious()

        #expect(model.trendSize == .long)
    }

    @Test func showPreviousAndNext() {
        let model = makeModel()
        model.load()
        #expect(!model.canShowNext)

        model.showPrevious()
        #expect(model.canShowNext)
        #expect(model.overview?.total == 40)

        model.showNext()
        #expect(model.period == .current(.month, now: now, calendar: calendar))
        #expect(model.overview?.total == 100)
    }

    @Test func showNextStopsOnTheCurrentPeriod() {
        let model = makeModel()

        model.showNext()

        #expect(model.period == .current(.month, now: now, calendar: calendar))
    }

    @Test func groupsSubcategoriesPersists() {
        let model = makeModel()
        #expect(model.groupsSubcategories)

        model.groupsSubcategories = false

        #expect(makeModel().groupsSubcategories == false)
    }

    @Test func incomeSwitchReloads() {
        let model = makeModel()
        model.load()

        model.type = .income

        #expect(model.overview?.total == 900)
    }

    @Test func revisionChangeKeepsSelection() throws {
        let model = makeModel()
        model.type = .expense
        model.trendSize = .long
        model.groupsSubcategories = false
        model.showPrevious()
        model.showNext()
        let period = model.period
        let revision = model.revision

        try Fixtures.seed(
            store, [Fixtures.transaction("d", amount: -60, category: "food", date: "2026-12-05T09:00:00Z")])
        #expect(model.revision != revision)
        model.revisionChanged()

        #expect(model.period == period)
        #expect(model.type == .expense)
        #expect(model.trendSize == .long)
        #expect(model.groupsSubcategories == false)
        #expect(model.overview?.total == 160)
    }

    @Test func oldestDateComesFromTransactions() {
        #expect(makeModel().oldestDate == Fixtures.date("2026-11-02T09:00:00Z"))
    }

    @Test func selectionCarriesTheChoices() {
        let model = makeModel()
        model.type = .income

        let selection = model.selection(for: "salary")

        #expect(selection.key == "salary")
        #expect(selection.type == .income)
        #expect(selection.period == model.period)
        #expect(selection.trendSize == .short)
        #expect(selection.groupsSubcategories)
    }

    @Test func showNextClipsCustomPeriodAtToday() {
        let model = makeModel()
        let from = Fixtures.date("2026-12-01T00:00:00Z")
        let to = Fixtures.date("2026-12-10T00:00:00Z")
        model.select(.custom(from: from, to: to, calendar: calendar))
        let nextStart = calendar.date(byAdding: .day, value: 10, to: from)!

        model.showNext()

        #expect(model.period.start == nextStart)
        #expect(model.period.end <= calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now))!)
        #expect(!model.canShowNext)
    }
}
