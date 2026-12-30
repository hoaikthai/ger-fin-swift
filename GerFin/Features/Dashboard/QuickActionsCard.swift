import SwiftUI

struct QuickActionsCard: View {
    let onSelect: (TransactionSheetMode) -> Void
    let onReports: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("dashboard.quickActions")
                .font(.headline)
            HStack(alignment: .top) {
                QuickAction(title: "dashboard.addIncome", systemImage: "plus", color: AppColors.income) {
                    onSelect(.income)
                }
                QuickAction(title: "dashboard.addExpense", systemImage: "minus", color: AppColors.expense) {
                    onSelect(.expense)
                }
                QuickAction(title: "dashboard.transfer", systemImage: "arrow.left.arrow.right", color: AppColors.savings) {
                    onSelect(.transfer)
                }
                QuickAction(title: "dashboard.viewReports", systemImage: "doc.text", color: AppColors.budget) {
                    onReports()
                }
                .accessibilityIdentifier("dashboard.viewReports")
            }
        }
        .cardStyle()
    }
}

private struct QuickAction: View {
    let title: LocalizedStringKey
    let systemImage: String
    let color: Color
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 8) {
                Image(systemName: systemImage)
                    .font(.title3)
                    .foregroundStyle(color)
                    .frame(width: 52, height: 52)
                    .background(color.opacity(0.1), in: RoundedRectangle(cornerRadius: 12))
                    .accessibilityHidden(true)
                Text(title)
                    .font(.caption.weight(.medium))
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.primary)
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.plain)
    }
}
