import Foundation
import Testing

@testable import GerFin

@MainActor
struct ReportBuilderTests {
    let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        calendar.firstWeekday = 2
        return calendar
    }()
    let accounts = ["acc-1": Fixtures.account("acc-1"), "usd": Fixtures.account("usd", currency: "USD")]
    let categories = [
        Fixtures.category("food", name: "Food"),
        Fixtures.category("street-food", name: "Street food", parentId: "food"),
        Fixtures.category("coffee", name: "Coffee"),
        Fixtures.category("orphan", name: "Orphan", parentId: "gone"),
        Fixtures.category("salary", name: "Salary", type: "income"),
    ]

    private func input(
        _ transactions: [TransactionDTO], now: String = "2026-12-20T12:00:00Z", kind: ReportKind = .month,
        type: TransactionType = .expense, groups: Bool = true, size: TrendSize = .short,
        categories: [CategoryDTO]? = nil
    ) -> ReportInput {
        let date = Fixtures.date(now)
        return ReportInput(
            transactions: transactions, categories: categories ?? self.categories, accounts: accounts,
            baseCurrency: "VND", converter: CurrencyConverter(rates: ["VND": 25_000]), type: type,
            groupsSubcategories: groups, period: .current(kind, now: date, calendar: calendar),
            trendSize: size, now: date, calendar: calendar)
    }

    private func overview(
        _ transactions: [TransactionDTO], now: String = "2026-12-20T12:00:00Z", kind: ReportKind = .month,
        type: TransactionType = .expense, groups: Bool = true, size: TrendSize = .short,
        categories: [CategoryDTO]? = nil
    ) -> ReportOverview {
        ReportBuilder.overview(
            input(transactions, now: now, kind: kind, type: type, groups: groups, size: size, categories: categories))
    }

    private func spend(
        _ id: String, _ amount: Decimal, _ category: String, _ date: String, account: String = "acc-1",
        relatedId: String? = nil
    ) -> TransactionDTO {
        Fixtures.transaction(id, amount: -amount, account: account, category: category, date: date, relatedId: relatedId)
    }

    @Test func groupsByCategoryAndRanks() {
        let result = overview([
            spend("a", 100, "coffee", "2026-12-02T09:00:00Z"),
            spend("b", 300, "food", "2026-12-03T09:00:00Z"),
            spend("c", 50, "coffee", "2026-12-04T09:00:00Z"),
        ])

        #expect(result.total == 450)
        #expect(result.rows.map(\.id) == ["food", "coffee"])
        #expect(result.rows.map(\.total) == [300, 150])
        #expect(result.rows.first?.name == "Food")
    }

    @Test func sharesSumToOne() {
        let result = overview([
            spend("a", 100, "coffee", "2026-12-02T09:00:00Z"),
            spend("b", 300, "food", "2026-12-03T09:00:00Z"),
        ])

        #expect(result.rows.map(\.share) == [0.75, 0.25])
        #expect(abs(result.rows.map(\.share).reduce(0, +) - 1) < 1e-9)
    }

    @Test func combinedFoldsSubcategoriesIntoParent() {
        let result = overview([
            spend("a", 100, "food", "2026-12-02T09:00:00Z"),
            spend("b", 40, "street-food", "2026-12-03T09:00:00Z"),
        ])

        #expect(result.rows.map(\.id) == ["food"])
        #expect(result.rows.map(\.total) == [140])
        #expect(result.rows.first?.name == "Food")
    }

    @Test func separateKeepsSubcategoryRows() {
        let result = overview(
            [
                spend("a", 100, "food", "2026-12-02T09:00:00Z"),
                spend("b", 40, "street-food", "2026-12-03T09:00:00Z"),
            ], groups: false)

        #expect(result.rows.map(\.id) == ["food", "street-food"])
        #expect(result.rows.map(\.name) == ["Food", "Food › Street food"])
        #expect(result.rows.map(\.total) == [100, 40])
    }

    @Test func missingParentIsTopLevel() {
        let result = overview([spend("a", 10, "orphan", "2026-12-02T09:00:00Z")])

        #expect(result.rows.map(\.id) == ["orphan"])
        #expect(result.rows.first?.name == "Orphan")
    }

    @Test func missingParentIsTopLevelWhenSeparate() {
        let result = overview([spend("a", 10, "orphan", "2026-12-02T09:00:00Z")], groups: false)

        #expect(result.rows.first?.name == "Orphan")
    }

    @Test func unknownCategoryIsUncategorized() {
        let result = overview([spend("a", 10, "nope", "2026-12-02T09:00:00Z")])

        #expect(result.rows.map(\.id) == [ReportBuilder.uncategorizedId])
        #expect(result.rows.first?.name == String(localized: "dashboard.spending.uncategorized"))
    }

    @Test func ignoresTransfersExcludedAndOtherType() {
        var excluded = spend("x", 5_000, "food", "2026-12-02T09:00:00Z")
        excluded.isExcludedFromReports = true
        let result = overview([
            spend("a", 100, "food", "2026-12-02T09:00:00Z"),
            spend("leg", 1_000, "food", "2026-12-03T09:00:00Z", relatedId: "other"),
            Fixtures.transaction("pay", amount: 7_000, category: "salary", date: "2026-12-03T09:00:00Z"),
            excluded,
        ])

        #expect(result.total == 100)
        #expect(result.rows.map(\.id) == ["food"])
    }

    @Test func unconvertibleSetsApproximate() {
        let result = overview([
            spend("a", 100, "food", "2026-12-02T09:00:00Z"),
            spend("b", 5, "food", "2026-12-02T09:00:00Z", account: "usd"),
        ])

        #expect(result.total == Decimal(125_100))
        let missing = overview(
            [spend("a", 100, "food", "2026-12-02T09:00:00Z"), spend("b", 5, "food", "2026-12-02T09:00:00Z", account: "ghost")]
        )
        #expect(missing.total == 100)
        #expect(missing.isApproximate)
        #expect(result.isApproximate == false)
    }

    @Test func ignoresTransactionsAfterToday() {
        let result = overview([
            spend("a", 100, "food", "2026-12-20T09:00:00Z"),
            spend("future", 999, "food", "2026-12-21T09:00:00Z"),
        ])

        #expect(result.total == 100)
        #expect(result.rows.map(\.total) == [100])
        #expect(result.trend.bars.last?.total == 100)
    }

    @Test func noChangeWhenNothingBefore() {
        let result = overview([spend("a", 100, "food", "2026-12-02T09:00:00Z")])

        #expect(result.before == 0)
        #expect(result.change == nil)
        #expect(result.rows.first?.change == nil)
    }

    @Test func changeComparesWithBefore() {
        let result = overview([
            spend("a", 150, "food", "2026-12-02T09:00:00Z"),
            spend("b", 100, "food", "2026-11-02T09:00:00Z"),
        ])

        #expect(result.before == 100)
        #expect(result.change == 0.5)
        #expect(result.rows.first?.before == 100)
        #expect(result.rows.first?.change == 0.5)
    }

    @Test func runningMonthComparesSameDays() {
        let result = overview([
            spend("a", 100, "food", "2026-12-10T09:00:00Z"),
            spend("b", 30, "food", "2026-11-10T09:00:00Z"),
            spend("c", 70, "food", "2026-11-25T09:00:00Z"),
        ])

        #expect(result.before == 30)
    }

    @Test func otherSliceAfterSeven() {
        let names = (1...9).map { "c\($0)" }
        let cats = names.map { Fixtures.category($0, name: $0) }
        let result = overview(
            names.enumerated().map { spend("t\($0.offset)", Decimal(100 - $0.offset * 10), $0.element, "2026-12-02T09:00:00Z") },
            categories: cats)

        #expect(result.rows.count == 9)
        #expect(result.slices.count == 7)
        #expect(result.slices.last?.id == "other")
        #expect(result.slices.last?.name == String(localized: "reports.other"))
        #expect(result.slices.last?.total == Decimal(90))
        #expect(result.slices.map(\.rank) == Array(0..<7))
        #expect(result.slices.first?.id == "c1")
    }

    @Test func sevenRowsAreAllSlices() {
        let names = (1...7).map { "c\($0)" }
        let cats = names.map { Fixtures.category($0, name: $0) }
        let result = overview(
            names.enumerated().map { spend("t\($0.offset)", Decimal(100 - $0.offset), $0.element, "2026-12-02T09:00:00Z") },
            categories: cats)

        #expect(result.slices.map(\.id) == names)
    }

    @Test func moversTopThreeByAbsoluteChange() {
        let cats = ["a", "b", "c", "d"].map { Fixtures.category($0, name: $0.uppercased()) }
        let result = overview(
            [
                spend("1", 100, "a", "2026-12-02T09:00:00Z"),
                spend("2", 10, "a", "2026-11-02T09:00:00Z"),
                spend("3", 5, "b", "2026-12-02T09:00:00Z"),
                spend("4", 200, "b", "2026-11-02T09:00:00Z"),
                spend("5", 50, "c", "2026-12-02T09:00:00Z"),
                spend("6", 20, "d", "2026-12-02T09:00:00Z"),
                spend("7", 20, "d", "2026-11-02T09:00:00Z"),
            ], categories: cats)

        #expect(result.movers.map(\.id) == ["b", "a", "c"])
        #expect(result.movers.map(\.change) == [-195, 90, 50])
        #expect(result.movers.first?.name == "B")
    }

    @Test func monthTrendHighlightsLastAndAveragesOthers() {
        let result = overview([
            spend("a", 60, "food", "2026-12-02T09:00:00Z"),
            spend("b", 30, "food", "2026-11-02T09:00:00Z"),
            spend("c", 90, "food", "2026-10-02T09:00:00Z"),
        ])

        #expect(result.trend.unit == .month)
        #expect(result.trend.bars.map(\.total) == [0, 0, 0, 90, 30, 60])
        #expect(result.trend.bars.map(\.isHighlighted) == [false, false, false, false, false, true])
        #expect(result.trend.average == 24)
        #expect(result.trend.highest == nil)
        #expect(result.trend.previousYear == nil)
    }

    @Test func yearTrendHasPreviousYearAndHighest() {
        let result = overview(
            [
                spend("a", 60, "food", "2026-03-02T09:00:00Z"),
                spend("b", 90, "food", "2026-05-02T09:00:00Z"),
                spend("c", 90, "food", "2026-06-02T09:00:00Z"),
                spend("p", 40, "food", "2025-02-02T09:00:00Z"),
            ], kind: .year)

        #expect(result.trend.bars.count == 12)
        #expect(result.trend.bars.map(\.total)[2...5] == [60, 0, 90, 90])
        #expect(result.trend.previousYear?.count == 12)
        #expect(result.trend.previousYear?[1] == 40)
        #expect(result.trend.highest?.id == Fixtures.date("2026-05-01T00:00:00Z"))
        #expect(result.trend.average == Decimal(20))
        #expect(result.trend.bars.contains { $0.isHighlighted } == false)
    }

    @Test func yearTrendWithoutSpendingHasNoHighest() {
        let result = overview([], kind: .year)

        #expect(result.trend.highest == nil)
        #expect(result.trend.average == 0)
        #expect(result.rows.isEmpty)
        #expect(result.slices.isEmpty)
    }

    @Test func singleDayCustomAverageIsThatDay() {
        let date = Fixtures.date("2026-12-20T12:00:00Z")
        let period = ReportPeriod.custom(from: date, to: date, calendar: calendar)
        var single = input([spend("a", 10, "food", "2026-12-20T09:00:00Z")])
        single.period = period
        let result = ReportBuilder.overview(single)

        #expect(result.trend.bars.map(\.total) == [10])
        #expect(result.trend.average == 10)
        #expect(result.trend.highest?.total == 10)
    }

    @Test func runningYearAverageIgnoresFutureMonths() {
        let result = overview(
            (1...6).map { spend("m\($0)", Decimal($0 * 10), "food", "2027-0\($0)-02T09:00:00Z") },
            now: "2027-06-15T12:00:00Z", kind: .year)

        #expect(result.trend.bars.count == 12)
        #expect(result.trend.average == Decimal(35))
        #expect(result.trend.highest?.total == 60)
    }

    @Test func incomeUsesIncomeRows() {
        let result = overview(
            [
                Fixtures.transaction("pay", amount: 7_000, category: "salary", date: "2026-12-03T09:00:00Z"),
                spend("a", 100, "food", "2026-12-02T09:00:00Z"),
            ], type: .income)

        #expect(result.total == 7_000)
        #expect(result.rows.map(\.id) == ["salary"])
    }

    @Test func matchesDashboardMonthTotal() {
        let transactions = [
            spend("a", 100, "food", "2026-12-02T09:00:00Z"),
            spend("b", 50, "coffee", "2026-12-20T09:00:00Z"),
            spend("c", 5, "food", "2026-12-05T09:00:00Z", account: "usd"),
            spend("future", 999, "food", "2026-12-21T09:00:00Z"),
            spend("old", 70, "food", "2026-11-05T09:00:00Z"),
        ]
        let now = Fixtures.date("2026-12-20T12:00:00Z")
        let insights = SpendingInsights.make(
            transactions: transactions, categoryNames: ["food": "Food", "coffee": "Coffee"], accounts: accounts,
            baseCurrency: "VND", converter: CurrencyConverter(rates: ["VND": 25_000]), overallBudget: nil,
            now: now, calendar: calendar)
        let result = overview(transactions)

        #expect(result.total == insights.monthToDate)
        #expect(result.before == insights.sameDaysLastMonth)
    }
}
