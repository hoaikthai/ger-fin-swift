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
                                value: amount(\.income), isPlaceholder: cashFlow.isPlaceholder)
                    SummaryItem(title: "dashboard.expenses", systemImage: "arrow.up", color: AppColors.expense,
                                value: amount(\.expense), isPlaceholder: cashFlow.isPlaceholder)
                }
                GridRow {
                    SummaryItem(title: "dashboard.savings", systemImage: "banknote", color: AppColors.savings,
                                value: amount(\.net), isPlaceholder: cashFlow.isPlaceholder)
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

    private func amount(_ keyPath: KeyPath<CashFlowSummary, Double>) -> String? {
        cashFlow.value.map { Formatters.currency($0.actual[keyPath: keyPath], code: currency) }
    }

    private var budgetText: String? {
        guard let loaded = budgetLeft.value else { return nil }
        guard let budget = loaded else { return "—" }
        return Formatters.currency(budget.amount, code: budget.currency)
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
