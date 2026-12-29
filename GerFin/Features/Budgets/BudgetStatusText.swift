import SwiftUI

struct BudgetStatusText: View {
    enum Style {
        case row
        case header
    }

    let progress: BudgetProgress
    var style: Style = .row

    var body: some View {
        if progress.isOverBudget {
            Text("budgets.overBy \(amount(abs(progress.left)))")
                .font(.caption)
                .foregroundStyle(AppColors.expense)
        } else if style == .header {
            Text("budgets.detail.daysLeft \(progress.daysLeft)")
                .font(.caption)
                .foregroundStyle(.secondary)
        } else if let perDay = progress.perDay {
            Text("budgets.perDay \(amount(perDay)) \(progress.daysLeft)")
                .font(.caption)
                .foregroundStyle(.secondary)
        } else if progress.isCommittedToRecurring {
            Text("budgets.allCommitted")
                .font(.caption)
                .foregroundStyle(.secondary)
        } else {
            Text("budgets.nothingLeft")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private func amount(_ value: Decimal) -> String {
        Formatters.currency(value, code: progress.currency, approximate: progress.isApproximate)
    }
}
