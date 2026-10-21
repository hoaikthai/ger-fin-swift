import SwiftUI

struct MonthSummaryCard: View {
    /// `nil` while setting up (placeholder).
    let cashFlow: CashFlowFigure?
    let budgetLeft: BudgetLeftFigure?
    let currency: String

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("dashboard.thisMonth")
                .font(.headline)

            Grid(horizontalSpacing: 16, verticalSpacing: 16) {
                GridRow {
                    SummaryItem(title: "dashboard.income", systemImage: "arrow.down", color: AppColors.income,
                                value: summary?.income, isPlaceholder: cashFlow == nil)
                    SummaryItem(title: "dashboard.expenses", systemImage: "arrow.up", color: AppColors.expense,
                                value: summary?.expenses, isPlaceholder: cashFlow == nil)
                }
                GridRow {
                    SummaryItem(title: "dashboard.savings", systemImage: "banknote", color: AppColors.savings,
                                value: summary?.savings, isPlaceholder: cashFlow == nil)
                    SummaryItem(title: "dashboard.budgetLeft", systemImage: "wallet.bifold", color: AppColors.budget,
                                value: budgetText, isPlaceholder: cashFlow == nil)
                }
            }
        }
        .cardStyle()
    }

    private var summary: MonthSummary? {
        cashFlow.map { MonthSummary(cashFlow: $0, currency: currency) }
    }

    private var budgetText: String? {
        guard cashFlow != nil else { return nil }
        guard let budgetLeft else { return "—" }
        return Formatters.currency(budgetLeft.remaining, code: budgetLeft.currency, approximate: budgetLeft.isApproximate)
    }
}

/// Display strings for the month tiles. Expense is negative; the Expenses tile shows its magnitude.
struct MonthSummary: Equatable {
    let income: String
    let expenses: String
    let savings: String

    init(cashFlow: CashFlowFigure, currency: String) {
        let approximate = cashFlow.isApproximate
        income = Formatters.currency(cashFlow.income, code: currency, approximate: approximate)
        expenses = Formatters.currency(abs(cashFlow.expense), code: currency, approximate: approximate)
        savings = Formatters.currency(cashFlow.net, code: currency, approximate: approximate)
    }
}

private struct SummaryItem: View {
    let title: LocalizedStringKey
    let systemImage: String
    let color: Color
    let value: String?
    let isPlaceholder: Bool

    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: systemImage)
                .font(.title3)
                .foregroundStyle(color)
                .padding(12)
                .background(color.opacity(0.1), in: RoundedRectangle(cornerRadius: 12))
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(value ?? "₫0,000,000")
                .font(.subheadline.bold())
                .redacted(reason: isPlaceholder ? .placeholder : [])
        }
        .frame(maxWidth: .infinity)
    }
}
