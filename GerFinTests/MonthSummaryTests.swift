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
}
