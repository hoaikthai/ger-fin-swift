import SwiftUI

struct MonthSummaryCard: View {
    /// `nil` while setting up (placeholder).
    let cashFlow: CashFlowFigure?
    let budgetLeft: BudgetProgress?
    let currency: String
    var onBudgetTap: () -> Void = {}
    @Environment(\.calendar) private var calendar

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("dashboard.thisMonth")
                    .font(.headline)
                Spacer()
                Text(MonthSummary.monthLabel(for: .now, calendar: calendar))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            HStack(alignment: .top, spacing: 16) {
                FigureColumn(
                    title: "dashboard.income", systemImage: "arrow.down", color: AppColors.income,
                    value: summary?.income, isPlaceholder: cashFlow == nil)
                FigureColumn(
                    title: "dashboard.expenses", systemImage: "arrow.up", color: AppColors.expense,
                    value: summary?.expenses, isPlaceholder: cashFlow == nil)
            }

            VStack(alignment: .leading, spacing: 4) {
                MonthBar(fraction: summary?.expenseRatio ?? 0, tint: AppColors.expense)
                Text(summary?.incomeSpentText ?? "100% of income spent")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .redacted(reason: cashFlow == nil ? .placeholder : [])
            }

            HStack {
                Text("dashboard.savings")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Spacer()
                Text(summary?.savings ?? "₫0,000,000")
                    .font(.subheadline.bold())
                    .foregroundStyle(AppColors.savings)
                    .redacted(reason: cashFlow == nil ? .placeholder : [])
            }

            Divider()

            Button(action: onBudgetTap) {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("dashboard.budgetLeft")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        Spacer()
                        Text(budgetText ?? "₫0,000,000")
                            .font(.subheadline.bold())
                            .foregroundStyle(AppColors.budget)
                            .redacted(reason: cashFlow == nil ? .placeholder : [])
                        Image(systemName: "chevron.right")
                            .font(.caption)
                            .foregroundStyle(.tertiary)
                    }
                    if cashFlow != nil, let budgetLeft {
                        MonthBar(fraction: budgetLeft.spentFraction, tint: AppColors.budget)
                    }
                    if let line = MonthSummary.budgetLine(budgetLeft) {
                        Text(line)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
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
    let expenseRatio: Double

    var incomeSpentText: String {
        let percent = Int((expenseRatio * 100).rounded())
        return String(localized: "dashboard.incomeSpent \(percent)")
    }

    static func monthLabel(for date: Date, calendar: Calendar) -> String {
        date.formatted(
            Date.FormatStyle(calendar: calendar, timeZone: calendar.timeZone)
                .month(.wide).year())
    }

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
        let spent = abs(cashFlow.expense)
        if cashFlow.income > 0 {
            expenseRatio = min(1, max(0, Double(truncating: (spent / cashFlow.income) as NSDecimalNumber)))
        } else {
            expenseRatio = spent > 0 ? 1 : 0
        }
    }
}

private struct FigureColumn: View {
    let title: LocalizedStringKey
    let systemImage: String
    let color: Color
    let value: String?
    let isPlaceholder: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Label(title, systemImage: systemImage)
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(value ?? "₫0,000,000")
                .font(.title3.bold())
                .foregroundStyle(color)
                .minimumScaleFactor(0.7)
                .lineLimit(1)
                .redacted(reason: isPlaceholder ? .placeholder : [])
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct MonthBar: View {
    let fraction: Double
    let tint: Color

    var body: some View {
        Capsule()
            .fill(tint.opacity(0.2))
            .overlay(alignment: .leading) {
                GeometryReader { proxy in
                    Capsule()
                        .fill(tint)
                        .frame(width: proxy.size.width * min(1, max(0, fraction)))
                }
            }
            .frame(height: 8)
            .accessibilityHidden(true)
    }
}
