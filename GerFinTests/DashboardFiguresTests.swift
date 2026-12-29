import Foundation
import Testing

@testable import GerFin

@MainActor
struct DashboardFiguresTests {
    let rates = ["VND": 25_000.0, "EUR": 0.5]

    private func figures(_ accounts: [AccountDTO], base: String = "VND") -> DashboardFigures {
        DashboardFigures(accounts: accounts, baseCurrency: base, rates: rates)
    }

    @Test func converterUsesUSDBasedRates() {
        let converter = CurrencyConverter(rates: rates)
        #expect(converter.convert(10, from: "USD", to: "VND") == 250_000)
        #expect(converter.convert(250_000, from: "VND", to: "USD") == 10)
        #expect(converter.convert(1, from: "EUR", to: "VND") == 50_000)
        #expect(converter.convert(5, from: "JPY", to: "VND") == nil)
        #expect(converter.convert(5, from: "JPY", to: "JPY") == 5)
    }

    @Test func netWorthSumsActiveAccountsInBaseCurrency() {
        let result = figures([
            Fixtures.account("vnd", currency: "VND", balance: 1_000_000),
            Fixtures.account("usd", currency: "USD", balance: 100),
            Fixtures.account("closed", currency: "VND", balance: 9_999_999, isActive: false),
        ]).netWorth(pending: [])

        #expect(result == Figure(amount: 3_500_000, isApproximate: false))
    }

    @Test func netWorthMissingRateIsApproximate() {
        let result = figures([Fixtures.account("vnd", balance: 1_000), Fixtures.account("jpy", currency: "JPY", balance: 5)])
            .netWorth(pending: [])
        #expect(result == Figure(amount: 1_000, isApproximate: true))
    }

    @Test func netWorthAddsPendingCreateUpdateAndDelete() {
        let accounts = [Fixtures.account("acc-1", balance: 1_000_000), Fixtures.account("closed", isActive: false)]
        let created = Fixtures.transaction("new", amount: -100)
        let updatedBase = Fixtures.transaction("upd", amount: -100)
        var updated = updatedBase
        updated.amount = -300
        let deleted = Fixtures.transaction("del", amount: -50)
        let onClosedAccount = Fixtures.transaction("closed-tx", amount: -7, account: "closed")
        let onUnknownAccount = Fixtures.transaction("ghost", amount: -9, account: "gone")

        let result = figures(accounts).netWorth(pending: [
            PendingEffect(current: created, base: nil),
            PendingEffect(current: updated, base: updatedBase),
            PendingEffect(current: nil, base: deleted),
            PendingEffect(current: onClosedAccount, base: nil),
            PendingEffect(current: onUnknownAccount, base: nil),
        ])

        // 1,000,000 − 100 − 200 + 50; closed and deleted accounts are not part of net worth.
        #expect(result == Figure(amount: 999_750, isApproximate: false))
    }

    @Test func cashFlowCountsIncomeAndExpenseWithoutTransfers() {
        let start = Fixtures.date("2026-10-01T00:00:00Z")
        let end = Fixtures.date("2026-10-09T12:00:00Z")
        let result = figures([Fixtures.account("acc-1"), Fixtures.account("usd", currency: "USD")]).cashFlow(
            [
                Fixtures.transaction("salary", amount: 8_000_000, date: "2026-10-05T00:00:00Z"),
                Fixtures.transaction("food", amount: -200_000, date: "2026-10-06T00:00:00Z"),
                Fixtures.transaction("usd", amount: -2, account: "usd", date: "2026-10-07T00:00:00Z"),
                Fixtures.transaction("leg", amount: -500_000, date: "2026-10-07T00:00:00Z", relatedId: "other"),
                Fixtures.transaction("sept", amount: -1, date: "2026-09-30T23:00:00Z"),
                Fixtures.transaction("later", amount: -1, date: "2026-10-09T13:00:00Z"),
            ], from: start, through: end)

        #expect(result == CashFlowFigure(income: 8_000_000, expense: -250_000, isApproximate: false))
        #expect(result.net == 7_750_000)
    }

    @Test func cashFlowIgnoresExcludedTransactions() {
        var excludedIncome = Fixtures.transaction("gift", amount: 300, date: "2026-10-06T00:00:00Z")
        excludedIncome.isExcludedFromReports = true
        var excludedExpense = Fixtures.transaction("loan", amount: -200, date: "2026-10-06T00:00:00Z")
        excludedExpense.isExcludedFromReports = true
        let result = figures([Fixtures.account("acc-1")]).cashFlow(
            [Fixtures.transaction("salary", amount: 1_000, date: "2026-10-05T00:00:00Z"), excludedIncome, excludedExpense],
            from: Fixtures.date("2026-10-01T00:00:00Z"), through: Fixtures.date("2026-10-31T00:00:00Z"))

        #expect(result == CashFlowFigure(income: 1_000, expense: 0, isApproximate: false))
    }

    @Test func budgetSpendingIgnoresExcludedTransactions() {
        var excluded = Fixtures.transaction("loan", amount: -40, date: "2026-10-03T00:00:00Z")
        excluded.isExcludedFromReports = true
        let result = figures([Fixtures.account("acc-1")]).progress(
            Fixtures.budget(amount: 1_000),
            transactions: [Fixtures.transaction("a", amount: -100, date: "2026-10-02T00:00:00Z"), excluded],
            categories: [], now: Fixtures.date("2026-10-10T00:00:00Z"))

        #expect(result.spent == 100)
    }

    @Test func budgetUpcomingSkipsExcludedTemplates() {
        var excluded = RecurringTransactionDTO(
            id: "ex", type: .expense, amount: -50, description: "x", categoryId: "cat-1", accountId: "acc-1",
            frequency: "monthly", startDate: Fixtures.date("2026-10-12T12:00:00Z"),
            nextDueDate: Fixtures.date("2026-10-12T12:00:00Z"))
        let counted = excluded
        excluded.isExcludedFromReports = true
        var other = counted
        other.id = "other"
        let result = figures([Fixtures.account("acc-1")]).progress(
            Fixtures.budget(amount: 1_000), transactions: [], categories: [], templates: [counted, other, excluded],
            now: Fixtures.date("2026-10-10T00:00:00Z"))

        #expect(result.upcoming == 100)
    }

    @Test func transactionOnUnknownAccountMakesCashFlowApproximate() {
        let result = figures([Fixtures.account("acc-1")]).cashFlow(
            [
                Fixtures.transaction("ok", amount: -100, date: "2026-10-05T00:00:00Z"),
                Fixtures.transaction("orphan", amount: -999, account: "deleted-account", date: "2026-10-05T00:00:00Z"),
            ], from: Fixtures.date("2026-10-01T00:00:00Z"), through: Fixtures.date("2026-10-31T00:00:00Z"))

        #expect(result == CashFlowFigure(income: 0, expense: -100, isApproximate: true))
    }

    @Test func overallMonthlyBudgetIsTheActiveMonthlyOneForToday() {
        var inactive = Fixtures.budget("inactive")
        inactive.isActive = false
        let budgets = [
            Fixtures.budget("category", categoryId: "food"),
            inactive,
            Fixtures.budget("september", start: "2026-09-01T00:00:00Z", end: "2026-09-30T00:00:00Z"),
            Fixtures.budget("october"),
        ]

        #expect(DashboardFigures.overallMonthlyBudget(in: budgets, now: Fixtures.date("2026-10-31T22:00:00Z"))?.id == "october")
        #expect(DashboardFigures.overallMonthlyBudget(in: budgets, now: Fixtures.date("2026-11-01T00:00:00Z")) == nil)
    }

    @Test func progressSubtractsExpensesInItsPeriod() {
        let budget = Fixtures.budget(amount: 5_000_000, carriedOver: 1_000_000)
        let result = figures([Fixtures.account("acc-1"), Fixtures.account("usd", currency: "USD")]).progress(
            budget,
            transactions: [
                Fixtures.transaction("a", amount: -1_000_000, date: "2026-10-02T00:00:00Z"),
                Fixtures.transaction("usd", amount: -4, account: "usd", date: "2026-10-03T00:00:00Z"),
                Fixtures.transaction("last-day", amount: -500_000, date: "2026-10-31T23:00:00Z"),
                Fixtures.transaction("income", amount: 9_000_000, date: "2026-10-04T00:00:00Z"),
                Fixtures.transaction("leg", amount: -700_000, date: "2026-10-04T00:00:00Z", relatedId: "x"),
                Fixtures.transaction("november", amount: -1, date: "2026-11-01T00:00:00Z"),
            ], categories: [], now: Fixtures.date("2026-10-10T00:00:00Z"))

        #expect(result.left == 4_400_000)
        #expect(result.total == 6_000_000)
        #expect(result.spent == 1_600_000)
        #expect(result.currency == "VND")
        #expect(result.isApproximate == false)
    }

    private func overallRows() -> [BudgetDTO] {
        [
            Fixtures.budget("yearly", periodType: "yearly", start: "2026-01-01T00:00:00Z", end: "2026-12-31T00:00:00Z"),
            Fixtures.budget(
                "custom-late", periodType: "custom", start: "2026-10-05T00:00:00Z", end: "2026-10-20T00:00:00Z",
                isRepeating: false),
            Fixtures.budget(
                "custom-early", periodType: "custom", start: "2026-10-05T00:00:00Z", end: "2026-10-12T00:00:00Z",
                isRepeating: false),
            Fixtures.budget("monthly"),
        ]
    }

    @Test func overallPrefersMonthly() {
        let now = Fixtures.date("2026-10-09T12:00:00Z")
        #expect(DashboardFigures.overallBudget(in: overallRows(), now: now)?.id == "monthly")
    }

    @Test func overallFallsBackToCustomThenYearly() {
        let now = Fixtures.date("2026-10-09T12:00:00Z")
        let withoutMonthly = overallRows().filter { $0.id != "monthly" }
        #expect(DashboardFigures.overallBudget(in: withoutMonthly, now: now)?.id == "custom-early")
        let yearlyOnly = withoutMonthly.filter { $0.periodType == "yearly" }
        #expect(DashboardFigures.overallBudget(in: yearlyOnly, now: now)?.id == "yearly")
    }

    @Test func overallIgnoresCategoryBudgets() {
        let budgets = [Fixtures.budget("food", categoryId: "food")]
        #expect(DashboardFigures.overallBudget(in: budgets, now: Fixtures.date("2026-10-09T12:00:00Z")) == nil)
        #expect(DashboardFigures.overallMonthlyBudget(in: budgets, now: Fixtures.date("2026-10-09T12:00:00Z")) == nil)
    }

    @Test func addsDecimalAmountsExactly() {
        let accounts = [
            Fixtures.account("a", currency: "USD", balance: Fixtures.money("0.1")),
            Fixtures.account("b", currency: "USD", balance: Fixtures.money("0.2")),
        ]
        let usd = DashboardFigures(accounts: accounts, baseCurrency: "USD", rates: rates)
        let flow = usd.cashFlow(
            [
                Fixtures.transaction("x", amount: Fixtures.money("0.1"), account: "a"),
                Fixtures.transaction("y", amount: Fixtures.money("0.2"), account: "b"),
            ], from: .distantPast, through: .distantFuture)

        #expect(usd.netWorth(pending: []).amount == Fixtures.money("0.3"))
        #expect(flow.income == Fixtures.money("0.3"))
    }

    @Test func dailySpendingGroupsByUTCDayAndSkipsNonSpending() {
        let budget = Fixtures.budget("b", amount: 100, start: "2026-12-01T00:00:00Z", end: "2026-12-31T00:00:00Z")
        var excluded = Fixtures.transaction("ex", amount: -900, date: "2026-12-02T09:00:00Z")
        excluded.isExcludedFromReports = true
        let transactions = [
            Fixtures.transaction("a", amount: -10, date: "2026-12-02T01:00:00Z"),
            Fixtures.transaction("b", amount: -20, date: "2026-12-02T23:30:00Z"),
            Fixtures.transaction("c", amount: -5, date: "2026-12-03T00:00:00Z"),
            Fixtures.transaction("income", amount: 500, date: "2026-12-02T09:00:00Z"),
            Fixtures.transaction("leg", amount: -700, date: "2026-12-02T09:00:00Z", relatedId: "x"),
            Fixtures.transaction("early", amount: -800, date: "2026-11-30T09:00:00Z"),
            excluded,
        ]
        let result = figures([Fixtures.account("acc-1")]).dailySpending(
            budget, transactions: transactions, categories: [])
        #expect(
            result == [
                BudgetPeriod.utcDate(year: 2026, month: 12, day: 2): 30,
                BudgetPeriod.utcDate(year: 2026, month: 12, day: 3): 5,
            ])
    }
}
