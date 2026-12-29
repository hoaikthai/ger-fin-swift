import Foundation
import Testing

@testable import GerFin

@MainActor
struct BudgetPaceWarningTests {
    @Test func exactAmountsByDefault() {
        let warning = BudgetPaceWarning(projectedSpent: 17_050_000, over: 2_050_000, perDay: 296_667, currency: "VND")
        #expect(warning.amounts.spent == "₫17,050,000")
        #expect(warning.amounts.over == "₫2,050,000")
        #expect(warning.amounts.perDay == "₫296,667")
    }

    @Test func approximateAmountsAreMarked() {
        var warning = BudgetPaceWarning(projectedSpent: 17_050_000, over: 2_050_000, perDay: nil, currency: "VND")
        warning.approximate = true
        #expect(warning.amounts.spent == "≈ ₫17,050,000")
        #expect(warning.amounts.over == "≈ ₫2,050,000")
        #expect(warning.amounts.perDay == nil)
    }
}
