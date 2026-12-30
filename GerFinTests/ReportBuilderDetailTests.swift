import Foundation
import Testing

@testable import GerFin

@MainActor
struct ReportBuilderDetailTests {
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
    ]

    private func input(
        _ transactions: [TransactionDTO], kind: ReportKind = .month, groups: Bool = true, size: TrendSize = .short
    ) -> ReportInput {
        let date = Fixtures.date("2026-12-20T12:00:00Z")
        return ReportInput(
            transactions: transactions, categories: categories, accounts: accounts, baseCurrency: "VND",
            converter: CurrencyConverter(rates: ["VND": 25_000]), type: .expense, groupsSubcategories: groups,
            period: .current(kind, now: date, calendar: calendar), trendSize: size, now: date, calendar: calendar)
    }

    private func spend(_ id: String, _ amount: Decimal, _ category: String, _ date: String, account: String = "acc-1")
        -> TransactionDTO
    {
        Fixtures.transaction(id, amount: -amount, account: account, category: category, date: date)
    }

    @Test func detailRowMatchesOverviewRow() {
        let transactions = [
            spend("a", 100, "food", "2026-12-02T09:00:00Z"),
            spend("b", 40, "street-food", "2026-12-03T09:00:00Z"),
            spend("c", 60, "coffee", "2026-12-04T09:00:00Z"),
            spend("d", 70, "food", "2026-11-04T09:00:00Z"),
        ]
        let request = input(transactions)
        let overview = ReportBuilder.overview(request)

        let detail = ReportBuilder.detail(request, key: "food")

        #expect(detail?.row == overview.rows.first { $0.id == "food" })
        #expect(detail?.row.total == 140)
    }

    @Test func combinedDetailListsSubcategories() {
        let detail = ReportBuilder.detail(
            input([
                spend("a", 100, "food", "2026-12-02T09:00:00Z"),
                spend("b", 40, "street-food", "2026-12-03T09:00:00Z"),
            ]), key: "food")

        #expect(detail?.subcategories.map(\.id) == ["food", "street-food"])
        #expect(detail?.subcategories.map(\.name) == ["Food (no subcategory)", "Street food"])
        #expect(detail?.subcategories.map(\.total) == [100, 40])
        #expect(detail?.subcategories.map(\.share) == [100.0 / 140, 40.0 / 140])
    }

    @Test func detailWithoutChildrenHasNoSubcategories() {
        let detail = ReportBuilder.detail(input([spend("a", 60, "coffee", "2026-12-04T09:00:00Z")]), key: "coffee")

        #expect(detail?.subcategories == [])
    }

    @Test func separateDetailHasNoSubcategories() {
        let detail = ReportBuilder.detail(
            input(
                [
                    spend("a", 100, "food", "2026-12-02T09:00:00Z"),
                    spend("b", 40, "street-food", "2026-12-03T09:00:00Z"),
                ], groups: false), key: "food")

        #expect(detail?.subcategories == [])
        #expect(detail?.row.total == 100)
        #expect(detail?.all.map(\.id) == ["a"])
    }

    @Test func largestIsTopFourByBaseAmount() {
        let detail = ReportBuilder.detail(
            input([
                spend("small", 10, "coffee", "2026-12-01T09:00:00Z"),
                spend("usd", 1, "coffee", "2026-12-02T09:00:00Z", account: "usd"),
                spend("vnd", 20_000, "coffee", "2026-12-03T09:00:00Z"),
                spend("mid", 500, "coffee", "2026-12-04T09:00:00Z"),
                spend("tie-old", 300, "coffee", "2026-12-05T09:00:00Z"),
                spend("tie-new", 300, "coffee", "2026-12-06T09:00:00Z"),
            ]), key: "coffee")

        #expect(detail?.largest.map(\.id) == ["usd", "vnd", "mid", "tie-new"])
        #expect(detail?.all.map(\.id) == ["tie-new", "tie-old", "mid", "vnd", "usd", "small"])
    }

    @Test func unconvertibleTransactionsAreNotListed() {
        let detail = ReportBuilder.detail(
            input([
                spend("a", 100, "coffee", "2026-12-02T09:00:00Z"),
                spend("b", 100, "coffee", "2026-12-03T09:00:00Z", account: "missing"),
            ]), key: "coffee")

        #expect(detail?.all.map(\.id) == ["a"])
        #expect(detail?.count == 1)
    }

    @Test func monthDetailTrendIsTwelveMonths() {
        let detail = ReportBuilder.detail(
            input([spend("a", 60, "coffee", "2026-12-04T09:00:00Z")], size: .short), key: "coffee")

        #expect(detail?.trend.bars.count == 12)
        #expect(detail?.trend.bars.last?.total == 60)
        #expect(detail?.trend.bars.last?.isHighlighted == true)
    }

    @Test func weekDetailTrendFollowsTrendSize() {
        let detail = ReportBuilder.detail(
            input([spend("a", 60, "coffee", "2026-12-16T09:00:00Z")], kind: .week, size: .short), key: "coffee")

        #expect(detail?.trend.bars.count == 8)
    }

    @Test func countsOnlyFigureRange() {
        let detail = ReportBuilder.detail(
            input([
                spend("a", 60, "coffee", "2026-12-04T09:00:00Z"),
                spend("b", 60, "coffee", "2026-12-05T09:00:00Z"),
                spend("c", 60, "coffee", "2026-11-05T09:00:00Z"),
            ]), key: "coffee")

        #expect(detail?.count == 2)
        #expect(detail?.all.map(\.id) == ["b", "a"])
    }

    @Test func unknownKeyIsNil() {
        let request = input([spend("a", 60, "coffee", "2026-12-04T09:00:00Z")])

        #expect(ReportBuilder.detail(request, key: "food") == nil)
        #expect(ReportBuilder.detail(request, key: "nope") == nil)
    }
}
