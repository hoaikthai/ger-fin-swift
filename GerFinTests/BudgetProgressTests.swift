import Foundation
import Testing

@testable import GerFin

@MainActor
struct BudgetProgressTests {
    private func figures(_ accounts: [AccountDTO] = [Fixtures.account("acc-1")], rates: [String: Double] = [:]) -> DashboardFigures {
        DashboardFigures(accounts: accounts, baseCurrency: "VND", rates: rates)
    }

    private let december = Fixtures.budget("dec", amount: 3_100_000, start: "2026-12-01T00:00:00Z", end: "2026-12-31T00:00:00Z")

    private func progress(
        _ budget: BudgetDTO, _ transactions: [TransactionDTO] = [], categories: [CategoryDTO] = [],
        templates: [RecurringTransactionDTO] = [], now: String,
        figures: DashboardFigures? = nil
    ) -> BudgetProgress {
        (figures ?? self.figures()).progress(
            budget, transactions: transactions, categories: categories,
            templates: templates, now: Fixtures.date(now))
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
        let result = progress(
            december, [Fixtures.transaction("a", amount: -3_200_000, date: "2026-12-01T09:00:00Z")],
            now: "2026-12-02T12:00:00Z")
        #expect(result.isOverBudget)
        #expect(result.perDay == nil)
    }

    @Test func exactlySpentHasNoPerDay() {
        let result = progress(
            december, [Fixtures.transaction("a", amount: -3_100_000, date: "2026-12-01T09:00:00Z")],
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
        let result = progress(
            budget,
            [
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
        let result = progress(
            december,
            [
                Fixtures.transaction("a", amount: -4, account: "usd", date: "2026-12-02T09:00:00Z")
            ], now: "2026-12-03T00:00:00Z", figures: converting)
        #expect(result.spent == 100_000)
        #expect(result.isApproximate == false)

        let missing = progress(
            december,
            [
                Fixtures.transaction("b", amount: -5, account: "jpy", date: "2026-12-02T09:00:00Z")
            ], now: "2026-12-03T00:00:00Z", figures: converting)
        #expect(missing.spent == 0)
        #expect(missing.isApproximate)
    }

    @Test func customRangeOnly() {
        let budget = Fixtures.budget(
            "custom", periodType: "custom", start: "2026-12-05T00:00:00Z", end: "2026-12-10T00:00:00Z",
            isRepeating: false)
        let result = progress(
            budget,
            [
                Fixtures.transaction("before", amount: -1, date: "2026-12-04T23:00:00Z"),
                Fixtures.transaction("inside", amount: -10, date: "2026-12-10T23:00:00Z"),
                Fixtures.transaction("after", amount: -100, date: "2026-12-11T00:00:00Z"),
            ], now: "2026-12-06T00:00:00Z")
        #expect(result.spent == 10)
    }

    private let tenMillion = Fixtures.budget("big", amount: 10_000_000, start: "2026-12-01T00:00:00Z", end: "2026-12-31T00:00:00Z")
    private let twoMillionSpent = [Fixtures.transaction("big-spent", amount: -2_000_000, date: "2026-12-02T09:00:00Z")]

    private func template(
        _ id: String = "r", type: TransactionType = .expense, amount: Decimal = 100_000,
        category: String = "cat-1", account: String = "acc-1", frequency: String = "weekly",
        next: String? = "2026-12-24T12:00:00Z", end: String? = nil,
        active: Bool = true
    ) -> RecurringTransactionDTO {
        RecurringTransactionDTO(
            id: id, type: type, amount: amount, description: "x", categoryId: category,
            accountId: account, frequency: frequency,
            startDate: Fixtures.date("2026-12-10T12:00:00Z"), endDate: end.map(Fixtures.date),
            nextDueDate: next.map(Fixtures.date), isActive: active)
    }

    private func upcoming(
        _ templates: [RecurringTransactionDTO], budget: BudgetDTO? = nil,
        categories: [CategoryDTO] = [], figures: DashboardFigures? = nil
    ) -> BudgetProgress {
        progress(
            budget ?? tenMillion, twoMillionSpent, categories: categories, templates: templates,
            now: "2026-12-23T08:00:00Z", figures: figures)
    }

    @Test func upcomingCountsActiveExpenseTemplatesInPeriod() {
        let result = upcoming([template()])
        #expect(result.upcoming == 200_000)
        #expect(result.left == 8_000_000)
        #expect(result.daysLeft == 9)
        #expect(result.perDay == Decimal(7_800_000) / 9)
    }

    @Test func upcomingExcludesIncomeInactiveAndEnded() {
        #expect(upcoming([template(type: .income)]).upcoming == 0)
        #expect(upcoming([template(active: false)]).upcoming == 0)
        #expect(upcoming([template(end: "2026-12-30T12:00:00Z")]).upcoming == 100_000)
        #expect(upcoming([template(next: "2027-01-02T12:00:00Z")]).upcoming == 0)
    }

    @Test func upcomingExcludesOccurrencesBeforePeriodStart() {
        let budget = Fixtures.budget("late", amount: 10_000_000, start: "2026-12-26T00:00:00Z", end: "2026-12-31T00:00:00Z")
        let result = upcoming([template(next: "2026-12-24T12:00:00Z")], budget: budget)
        #expect(result.upcoming == 100_000)
    }

    @Test func upcomingIncludesDueDateBeforeToday() {
        #expect(upcoming([template(frequency: "daily", next: "2026-12-20T12:00:00Z")]).upcoming == Decimal(12 * 100_000))
        #expect(upcoming([template(frequency: "monthly", next: "2026-12-22T12:00:00Z")]).upcoming == 100_000)
    }

    @Test func upcomingFiltersByBudgetCategory() {
        var budget = tenMillion
        budget.categoryId = "food"
        let categories = [
            Fixtures.category("food", name: "Food"), Fixtures.category("coffee", name: "Coffee", parentId: "food"),
            Fixtures.category("rent", name: "Rent"),
        ]
        let result = upcoming(
            [
                template("a", category: "food"), template("b", category: "coffee"),
                template("c", category: "rent"),
            ], budget: budget, categories: categories)
        #expect(result.upcoming == Decimal(4 * 100_000))
    }

    @Test func upcomingConvertsCurrencyAndFlagsMissingRate() {
        let accounts = [Fixtures.account("acc-1"), Fixtures.account("usd", currency: "USD"), Fixtures.account("jpy", currency: "JPY")]
        let converting = figures(accounts, rates: ["VND": 25_000])
        let converted = upcoming([template(amount: 4, account: "usd")], figures: converting)
        #expect(converted.upcoming == 200_000)
        #expect(converted.isApproximate == false)

        let missing = upcoming([template(amount: 4, account: "jpy")], figures: converting)
        #expect(missing.upcoming == 0)
        #expect(missing.isApproximate)
    }

    @Test func perDayNilWhenUpcomingUsesAllLeft() {
        let result = upcoming([template(amount: 4_000_000)])
        #expect(result.left == 8_000_000)
        #expect(result.upcoming == 8_000_000)
        #expect(result.perDay == nil)
        #expect(result.isOverBudget == false)
    }

    @Test func upcomingAboveLeftIsCommittedNotOver() {
        let result = upcoming([template(amount: 5_000_000)])
        #expect(result.upcoming > result.left)
        #expect(result.left > 0)
        #expect(result.perDay == nil)
        #expect(result.isOverBudget == false)
        #expect(result.isCommittedToRecurring)
    }

    @Test func plainProgressIsNotCommitted() {
        #expect(upcoming([template()]).isCommittedToRecurring == false)
        #expect(
            progress(
                december, [Fixtures.transaction("a", amount: -3_100_000, date: "2026-12-01T09:00:00Z")],
                now: "2026-12-02T12:00:00Z"
            ).isCommittedToRecurring == false)
    }
}
