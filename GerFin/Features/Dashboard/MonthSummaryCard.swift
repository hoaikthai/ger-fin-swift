import SwiftUI

struct MonthSummaryCard: View {
    let cashFlow: LoadState<CashFlow>
    let budgetLeft: LoadState<BudgetLeft?>
    let currency: String
    let retryCashFlow: () -> Void
    let retryBudget: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("dashboard.thisMonth")
                .font(.headline)

            Grid(horizontalSpacing: 16, verticalSpacing: 16) {
                GridRow {
                    SummaryItem(title: "dashboard.income", systemImage: "arrow.down", color: AppColors.income,
                                value: summary?.income, isPlaceholder: cashFlow.isPlaceholder)
                    SummaryItem(title: "dashboard.expenses", systemImage: "arrow.up", color: AppColors.expense,
                                value: summary?.expenses, isPlaceholder: cashFlow.isPlaceholder)
                }
                GridRow {
                    SummaryItem(title: "dashboard.savings", systemImage: "banknote", color: AppColors.savings,
                                value: summary?.savings, isPlaceholder: cashFlow.isPlaceholder)
                    SummaryItem(title: "dashboard.budgetLeft", systemImage: "wallet.bifold", color: AppColors.budget,
                                value: budgetText, isPlaceholder: budgetLeft.isPlaceholder)
                }
            }

            if let message = cashFlow.errorMessage {
                InlineErrorView(message: message, retry: retryCashFlow)
                    .foregroundStyle(.secondary)
            }
            if let message = budgetLeft.errorMessage {
                InlineErrorView(message: message, retry: retryBudget)
                    .foregroundStyle(.secondary)
            }
        }
        .cardStyle()
    }

    private var summary: MonthSummary? {
        cashFlow.value.map { MonthSummary(actual: $0.actual, currency: currency) }
    }

    private var budgetText: String? {
        guard let loaded = budgetLeft.value else { return nil }
        guard let budget = loaded else { return "—" }
        return Formatters.currency(budget.amount, code: budget.currency)
    }
}

/// Display strings for the month tiles. The API reports expense as a negative
/// sum; the Expenses tile shows its magnitude.
struct MonthSummary: Equatable {
    let income: String
    let expenses: String
    let savings: String

    init(actual: CashFlowSummary, currency: String) {
        income = Formatters.currency(actual.income, code: currency)
        expenses = Formatters.currency(abs(actual.expense), code: currency)
        savings = Formatters.currency(actual.net, code: currency)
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
            Text(value ?? (isPlaceholder ? "₫0,000,000" : "—"))
                .font(.subheadline.bold())
                .redacted(reason: isPlaceholder ? .placeholder : [])
        }
        .frame(maxWidth: .infinity)
    }
}
