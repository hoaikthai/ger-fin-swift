import SwiftUI

struct TransactionRow: View {
    let transaction: Transaction

    private var color: Color { transaction.isIncome ? AppColors.income : AppColors.expense }

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: CategoryIcon.symbol(for: transaction.category?.name))
                .foregroundStyle(color)
                .frame(width: 36, height: 36)
                .background(color.opacity(0.1), in: RoundedRectangle(cornerRadius: 8))

            VStack(alignment: .leading, spacing: 2) {
                Text(transaction.description)
                    .font(.subheadline.weight(.medium))
                    .lineLimit(1)
                Text(transaction.category?.name ?? "")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer(minLength: 8)

            VStack(alignment: .trailing, spacing: 2) {
                Text(Formatters.signedCurrency(transaction.amount, code: transaction.currency, positive: transaction.isIncome))
                    .font(.subheadline.bold())
                    .foregroundStyle(color)
                Text(Formatters.date(transaction.transactionDate))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 8)
    }
}

extension Transaction {
    static let placeholder = Transaction(
        id: "placeholder", type: .expense, amount: 100_000, description: "Placeholder transaction",
        transactionDate: .now, category: Category(name: "Category"), account: nil, baseCurrency: "VND"
    )
}
