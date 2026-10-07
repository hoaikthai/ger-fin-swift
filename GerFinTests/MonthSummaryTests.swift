import Testing
@testable import GerFin

struct MonthSummaryTests {
    @Test func expensesShowPositiveMagnitudeFromNegativeApiValue() {
        let summary = MonthSummary(actual: CashFlowSummary(income: 8_500_000, expense: -6_200_000, net: 2_300_000), currency: "VND")
        #expect(summary.income == "₫8,500,000")
        #expect(summary.expenses == "₫6,200,000")
        #expect(summary.savings == "₫2,300,000")
    }

    @Test func savingsKeepsNegativeSign() {
        let summary = MonthSummary(actual: CashFlowSummary(income: 100, expense: -300, net: -200), currency: "VND")
        #expect(summary.expenses == "₫300")
        #expect(summary.savings == "−₫200")
    }
}
