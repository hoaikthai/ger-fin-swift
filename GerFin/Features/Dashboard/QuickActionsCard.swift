import SwiftUI

/// Placeholder actions, matching the Flutter app (no-ops for now).
struct QuickActionsCard: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("dashboard.quickActions")
                .font(.headline)
            HStack(alignment: .top) {
                QuickAction(title: "dashboard.addIncome", systemImage: "plus", color: AppColors.income)
                QuickAction(title: "dashboard.addExpense", systemImage: "minus", color: AppColors.expense)
                QuickAction(title: "dashboard.transfer", systemImage: "arrow.left.arrow.right", color: AppColors.savings)
                QuickAction(title: "dashboard.viewReports", systemImage: "doc.text", color: AppColors.budget)
            }
        }
        .cardStyle()
    }
}

private struct QuickAction: View {
    let title: LocalizedStringKey
    let systemImage: String
    let color: Color

    var body: some View {
        Button {} label: {
            VStack(spacing: 8) {
                Image(systemName: systemImage)
                    .font(.title3)
                    .foregroundStyle(color)
                    .frame(width: 52, height: 52)
                    .background(color.opacity(0.1), in: RoundedRectangle(cornerRadius: 12))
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
