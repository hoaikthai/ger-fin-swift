import Foundation
import Testing

@testable import GerFin

@MainActor
struct SpendingInsightsTests {
    let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }()
    let accounts = ["acc-1": Fixtures.account("acc-1"), "usd": Fixtures.account("usd", currency: "USD")]
    let names = ["food": "Food", "coffee": "Coffee", "rent": "Rent"]

    private func insights(_ transactions: [TransactionDTO], now: String, budget: Decimal? = nil) -> SpendingInsights {
        SpendingInsights.make(
            transactions: transactions, categoryNames: names, accounts: accounts, baseCurrency: "VND",
            converter: CurrencyConverter(rates: ["VND": 25_000]), overallBudget: budget,
            now: Fixtures.date(now), calendar: calendar)
    }

    private func spend(
        _ id: String, _ amount: Decimal, _ category: String, _ date: String, account: String = "acc-1",
        relatedId: String? = nil
    ) -> TransactionDTO {
        Fixtures.transaction(id, amount: -amount, account: account, category: category, date: date, relatedId: relatedId)
    }

    private var october: [TransactionDTO] {
        [
            spend("o1", 100, "food", "2026-10-02T09:00:00Z"),
            spend("o2", 50, "coffee", "2026-10-06T09:00:00Z"),
            spend("o3", 10, "food", "2026-10-07T23:00:00Z"),
            spend("future", 999, "food", "2026-10-08T09:00:00Z"),
            spend("leg", 1_000, "food", "2026-10-03T09:00:00Z", relatedId: "other"),
            Fixtures.transaction("salary", amount: 5_000, category: "food", date: "2026-10-03T09:00:00Z"),
            spend("s1", 200, "food", "2026-09-03T09:00:00Z"),
            spend("s2", 20, "coffee", "2026-09-07T09:00:00Z"),
            spend("s3", 500, "rent", "2026-09-20T09:00:00Z"),
            spend("a1", 300, "rent", "2026-08-10T09:00:00Z"),
        ]
    }

    @Test func insightsIgnoreExcludedTransactions() {
        var excluded = spend("excluded", 5_000, "food", "2026-10-02T09:00:00Z")
        excluded.isExcludedFromReports = true
        let result = insights(october + [excluded], now: "2026-10-07T12:00:00Z")

        #expect(result.monthToDate == 160)
        #expect(result.months.map(\.total) == [0, 0, 0, 300, 720, 160])
    }

    @Test func comparesMonthToDateWithSameDaysLastMonth() {
        let result = insights(october, now: "2026-10-07T12:00:00Z")

        #expect(result.monthToDate == 160)
        #expect(result.sameDaysLastMonth == 220)
        #expect(result.changeRatio == (160.0 - 220.0) / 220.0)
        #expect(result.isApproximate == false)
    }

    @Test func sixMonthsOldestFirstWithAverageOfFullMonths() {
        let result = insights(october, now: "2026-10-07T12:00:00Z")

        #expect(result.months.map(\.total) == [0, 0, 0, 300, 720, 160])
        #expect(result.months.map(\.isCurrent) == [false, false, false, false, false, true])
        #expect(result.months.first?.start == Fixtures.date("2026-05-01T00:00:00Z"))
        #expect(result.averageOfFullMonths == 204)
    }

    @Test func topMoversCompareTheSameDayWindows() {
        let result = insights(october, now: "2026-10-07T12:00:00Z")

        #expect(
            result.movers == [
                SpendingInsights.Mover(category: "Food", change: -90),
                SpendingInsights.Mover(category: "Coffee", change: 30),
            ])
    }

    @Test func projectionFromDaySix() {
        let result = insights(october, now: "2026-10-07T12:00:00Z", budget: 400)

        #expect(result.projection == SpendingInsights.Projection(total: 160.0 / 7 * 31, lastMonthTotal: 720, budget: 400))
        #expect(insights(october, now: "2026-10-05T12:00:00Z").projection == nil)
    }

    @Test func lastMonthWindowStopsAtItsLastDay() {
        let feb = [spend("f", 100, "food", "2026-02-28T09:00:00Z"), spend("m", 10, "food", "2026-03-30T09:00:00Z")]
        #expect(insights(feb, now: "2026-03-31T12:00:00Z").sameDaysLastMonth == 100)

        let sep = [spend("s", 70, "food", "2026-09-30T09:00:00Z")]
        #expect(insights(sep, now: "2026-10-31T12:00:00Z").sameDaysLastMonth == 70)
    }

    @Test func noRatioWhenLastMonthWasZero() {
        let result = insights([spend("o", 10, "food", "2026-10-02T09:00:00Z")], now: "2026-10-07T12:00:00Z")
        #expect(result.changeRatio == nil)
    }

    @Test func convertsAndFlagsUnknownAccounts() {
        let result = insights(
            [
                spend("usd", 2, "food", "2026-10-02T09:00:00Z", account: "usd"),
                spend("ghost", 5, "food", "2026-10-02T09:00:00Z", account: "deleted"),
            ], now: "2026-10-07T12:00:00Z")

        #expect(result.monthToDate == 50_000)
        #expect(result.isApproximate)
    }
}
