import Foundation
import Testing
@testable import GerFin

@MainActor
struct BudgetProgressTests {
    private func figures(_ accounts: [AccountDTO] = [Fixtures.account("acc-1")], rates: [String: Double] = [:]) -> DashboardFigures {
        DashboardFigures(accounts: accounts, baseCurrency: "VND", rates: rates)
    }

    private let december = Fixtures.budget("dec", amount: 3_100_000, start: "2026-12-01T00:00:00Z", end: "2026-12-31T00:00:00Z")

    private func progress(_ budget: BudgetDTO, _ transactions: [TransactionDTO] = [], categories: [CategoryDTO] = [],
                          now: String, figures: DashboardFigures? = nil) -> BudgetProgress {
        (figures ?? self.figures()).progress(budget, transactions: transactions, categories: categories, now: Fixtures.date(now))
    }

    private var spentTen: [TransactionDTO] {
        [Fixtures.transaction("a", amount: -100_000, date: "2026-12-01T09:00:00Z")]
    }

    @Test func leftAndPerDay() {
        let result = progress(december, spentTen, now: "2026-12-02T12:00:00Z")
        #expect(result.left == 3_000_000)
        #expect(result.daysLeft == 30)
        #expect(result.perDay == 100_000)
    }

    @Test func lastDayHasOneDayLeft() {
        let result = progress(december, spentTen, now: "2026-12-31T23:00:00Z")
        #expect(result.daysLeft == 1)
        #expect(result.perDay == result.left)
    }

    @Test func utcDateDecidesTodayEast() {
        #expect(progress(december, now: "2027-01-01T01:00:00+07:00").daysLeft == 1)
    }

    @Test func utcDateDecidesTodayWest() {
        #expect(progress(december, now: "2026-12-31T22:00:00-05:00").daysLeft == 0)
    }

    @Test func overBudgetHasNoPerDay() {
        let result = progress(december, [Fixtures.transaction("a", amount: -3_200_000, date: "2026-12-01T09:00:00Z")],
                              now: "2026-12-02T12:00:00Z")
        #expect(result.isOverBudget)
        #expect(result.perDay == nil)
    }

    @Test func exactlySpentHasNoPerDay() {
        let result = progress(december, [Fixtures.transaction("a", amount: -3_100_000, date: "2026-12-01T09:00:00Z")],
                              now: "2026-12-02T12:00:00Z")
        #expect(result.left == 0)
        #expect(result.perDay == nil)
        #expect(result.isOverBudget == false)
    }

    @Test func carriedOverCounts() {
        var budget = december
        budget.carriedOver = 900_000
        let result = progress(budget, spentTen, now: "2026-12-02T12:00:00Z")
        #expect(result.total == 4_000_000)
        #expect(result.left == 3_900_000)
    }

    @Test func categoryCountsChildrenNotTransfers() {
        var budget = december
        budget.categoryId = "food"
        let categories = [
            Fixtures.category("food", name: "Food"),
            Fixtures.category("coffee", name: "Coffee", parentId: "food"),
            Fixtures.category("rent", name: "Rent"),
        ]
        let result = progress(budget, [
            Fixtures.transaction("parent", amount: -10, category: "food", date: "2026-12-02T09:00:00Z"),
            Fixtures.transaction("child", amount: -20, category: "coffee", date: "2026-12-02T09:00:00Z"),
            Fixtures.transaction("other", amount: -40, category: "rent", date: "2026-12-02T09:00:00Z"),
            Fixtures.transaction("leg", amount: -80, category: "food", date: "2026-12-02T09:00:00Z", relatedId: "x"),
        ], categories: categories, now: "2026-12-03T00:00:00Z")
        #expect(result.spent == 30)
    }

    @Test func convertsToBudgetCurrency() {
        let accounts = [Fixtures.account("acc-1"), Fixtures.account("usd", currency: "USD"), Fixtures.account("jpy", currency: "JPY")]
        let converting = figures(accounts, rates: ["VND": 25_000])
        let result = progress(december, [
            Fixtures.transaction("a", amount: -4, account: "usd", date: "2026-12-02T09:00:00Z"),
        ], now: "2026-12-03T00:00:00Z", figures: converting)
        #expect(result.spent == 100_000)
        #expect(result.isApproximate == false)

        let missing = progress(december, [
            Fixtures.transaction("b", amount: -5, account: "jpy", date: "2026-12-02T09:00:00Z"),
        ], now: "2026-12-03T00:00:00Z", figures: converting)
        #expect(missing.spent == 0)
        #expect(missing.isApproximate)
    }

    @Test func customRangeOnly() {
        let budget = Fixtures.budget("custom", periodType: "custom", start: "2026-12-05T00:00:00Z", end: "2026-12-10T00:00:00Z",
                                     isRepeating: false)
        let result = progress(budget, [
            Fixtures.transaction("before", amount: -1, date: "2026-12-04T23:00:00Z"),
            Fixtures.transaction("inside", amount: -10, date: "2026-12-10T23:00:00Z"),
            Fixtures.transaction("after", amount: -100, date: "2026-12-11T00:00:00Z"),
        ], now: "2026-12-06T00:00:00Z")
        #expect(result.spent == 10)
    }
}
