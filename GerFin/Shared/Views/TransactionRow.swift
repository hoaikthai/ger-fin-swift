import SwiftUI

struct TransactionRow: View {
    let item: TransactionItem

    private var color: Color { item.isIncome ? AppColors.income : AppColors.expense }

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: CategoryIcon.symbol(for: item.categoryName))
                .foregroundStyle(color)
                .frame(width: 36, height: 36)
                .background(color.opacity(0.1), in: RoundedRectangle(cornerRadius: 8))
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                Text(item.description)
                    .font(.subheadline.weight(.medium))
                    .lineLimit(1)
                HStack(spacing: 6) {
                    Text(item.categoryName ?? "")
                    if item.isExcludedFromReports {
                        Image(systemName: "eye.slash")
                            .accessibilityLabel(Text("transactions.excludedFromReports"))
                    }
                    if item.isRecurring {
                        Image(systemName: "repeat")
                            .accessibilityLabel(Text("recurring.repeatIcon"))
                    }
                    SyncStatusMarker(status: item.status, pendingIdentifier: "transaction.pending")
                }
                .font(.caption)
                .foregroundStyle(.secondary)
                .labelStyle(.titleAndIcon)
            }

            Spacer(minLength: 8)

            VStack(alignment: .trailing, spacing: 2) {
                Text(Formatters.signedCurrency(item.amount, code: item.currency, positive: item.isIncome))
                    .font(.subheadline.bold())
                    .foregroundStyle(color)
                Text(Formatters.date(item.date))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 8)
    }
}
