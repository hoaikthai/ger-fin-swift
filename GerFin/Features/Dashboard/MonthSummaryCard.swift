import SwiftUI

struct MonthSummaryCard: View {
    /// `nil` while setting up (placeholder).
    let cashFlow: CashFlowFigure?
    let budgetLeft: BudgetProgress?
    let currency: String
    var onBudgetTap: () -> Void = {}

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("dashboard.thisMonth")
                .font(.headline)

            Grid(horizontalSpacing: 16, verticalSpacing: 16) {
                GridRow {
                    SummaryItem(
                        title: "dashboard.income", systemImage: "arrow.down", color: AppColors.income,
                        value: summary?.income, isPlaceholder: cashFlow == nil)
                    SummaryItem(
                        title: "dashboard.expenses", systemImage: "arrow.up", color: AppColors.expense,
                        value: summary?.expenses, isPlaceholder: cashFlow == nil)
                }
                GridRow {
                    SummaryItem(
                        title: "dashboard.savings", systemImage: "banknote", color: AppColors.savings,
                        value: summary?.savings, isPlaceholder: cashFlow == nil)
                    Button(action: onBudgetTap) {
                        SummaryItem(
                            title: "dashboard.budgetLeft", systemImage: "wallet.bifold", color: AppColors.budget,
                            value: budgetText, detail: MonthSummary.budgetLine(budgetLeft),
                            isPlaceholder: cashFlow == nil)
                    }
                    .buttonStyle(.plain)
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
        return Formatters.currency(budgetLeft.left, code: budgetLeft.currency, approximate: budgetLeft.isApproximate)
    }
}

/// Display strings for the month tiles. Expense is negative; the Expenses tile shows its magnitude.
struct MonthSummary: Equatable {
    let income: String
    let expenses: String
    let savings: String

    static func budgetLine(_ progress: BudgetProgress?) -> String? {
        guard let progress else { return nil }
        if progress.isOverBudget { return String(localized: "dashboard.budgetLeft.over") }
        if progress.isCommittedToRecurring { return String(localized: "budgets.allCommitted") }
        guard let perDay = progress.perDay else { return nil }
        let amount = Formatters.currency(perDay, code: progress.currency, approximate: progress.isApproximate)
        return String(localized: "dashboard.budgetLeft.perDay \(amount) \(progress.daysLeft)")
    }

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
    var detail: String?
    let isPlaceholder: Bool

    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: systemImage)
                .font(.title3)
                .foregroundStyle(color)
                .padding(12)
                .background(color.opacity(0.1), in: RoundedRectangle(cornerRadius: 12))
                .accessibilityHidden(true)
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(value ?? "₫0,000,000")
                .font(.subheadline.bold())
                .redacted(reason: isPlaceholder ? .placeholder : [])
            if let detail {
                Text(detail)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
        }
        .frame(maxWidth: .infinity)
    }
}
