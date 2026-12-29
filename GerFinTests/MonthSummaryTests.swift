import Foundation
import Testing

@testable import GerFin

struct MonthSummaryTests {
    @Test func expensesShowPositiveMagnitude() {
        let summary = MonthSummary(cashFlow: CashFlowFigure(income: 8_500_000, expense: -6_200_000), currency: "VND")
        #expect(summary.income == "₫8,500,000")
        #expect(summary.expenses == "₫6,200,000")
        #expect(summary.savings == "₫2,300,000")
    }

    @Test func savingsKeepsNegativeSignAndApproximateMarker() {
        let summary = MonthSummary(cashFlow: CashFlowFigure(income: 100, expense: -300, isApproximate: true), currency: "VND")
        #expect(summary.expenses == "≈ ₫300")
        #expect(summary.savings == "≈ −₫200")
    }

    private func progress(
        left: Decimal, perDay: Decimal?, daysLeft: Int, over: Bool = false,
        upcoming: Decimal = 0
    ) -> BudgetProgress {
        BudgetProgress(
            spent: 0, total: 0, left: left, currency: "VND", daysLeft: daysLeft, upcoming: upcoming, perDay: perDay,
            isOverBudget: over, isApproximate: false)
    }

    @Test func budgetLineShowsPerDay() {
        #expect(MonthSummary.budgetLine(progress(left: 600_000, perDay: 200_000, daysLeft: 3)) == "≈ ₫200,000/day · 3 days")
        #expect(MonthSummary.budgetLine(progress(left: 200_000, perDay: 200_000, daysLeft: 1)) == "≈ ₫200,000/day · 1 day")
    }

    @Test func budgetLineShowsOver() {
        #expect(MonthSummary.budgetLine(progress(left: -5, perDay: nil, daysLeft: 3, over: true)) == "Over budget")
    }

    @Test func budgetLineShowsAllCommitted() {
        #expect(
            MonthSummary.budgetLine(progress(left: 300_000, perDay: nil, daysLeft: 3, upcoming: 500_000))
                == "All of it is needed for recurring payments")
    }

    @Test func noBudgetNoLine() {
        #expect(MonthSummary.budgetLine(nil) == nil)
        #expect(MonthSummary.budgetLine(progress(left: 0, perDay: nil, daysLeft: 3)) == nil)
    }

    @Test func listPerDayLineUsesSingularForOneDay() {
        let one = String(localized: "budgets.perDay \("₫1") \(1)")
        let two = String(localized: "budgets.perDay \("₫1") \(2)")
        #expect(one == "≈ ₫1/day · 1 day left")
        #expect(two == "≈ ₫1/day · 2 days left")
    }

    @Test func expenseRatioIsShareOfIncome() {
        let summary = MonthSummary(cashFlow: CashFlowFigure(income: 10_000_000, expense: -2_500_000), currency: "VND")
        #expect(summary.expenseRatio == 0.25)
    }

    @Test func expenseRatioWithoutIncomeIsFullWhenSpending() {
        #expect(MonthSummary(cashFlow: CashFlowFigure(income: 0, expense: -1), currency: "VND").expenseRatio == 1)
    }

    @Test func expenseRatioWithNothingIsZero() {
        #expect(MonthSummary(cashFlow: CashFlowFigure(income: 0, expense: 0), currency: "VND").expenseRatio == 0)
    }

    @Test func expenseRatioIsCappedAtOne() {
        #expect(MonthSummary(cashFlow: CashFlowFigure(income: 100, expense: -300), currency: "VND").expenseRatio == 1)
    }

    @Test func incomeSpentTextShowsRoundedPercent() {
        let summary = MonthSummary(cashFlow: CashFlowFigure(income: 10_000_000, expense: -5_200_000), currency: "VND")
        #expect(summary.incomeSpentText == "52% of income spent")
    }

    @Test func monthLabelUsesCalendarTimeZone() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = Locale(identifier: "en_US")
        let date = Date(timeIntervalSince1970: 1_798_757_400)
        calendar.timeZone = TimeZone(secondsFromGMT: 7 * 3600)!
        #expect(MonthSummary.monthLabel(for: date, calendar: calendar) == "January 2027")
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        #expect(MonthSummary.monthLabel(for: date, calendar: calendar) == "December 2026")
    }
}
