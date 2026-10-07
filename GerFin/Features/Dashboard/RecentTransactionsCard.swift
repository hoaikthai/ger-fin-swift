import SwiftUI

struct RecentTransactionsCard: View {
    let state: LoadState<[Transaction]>
    let retry: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("dashboard.recentTransactions")
                    .font(.headline)
                Spacer()
                Button("dashboard.viewAll") {}
                    .font(.subheadline)
                    .foregroundStyle(AppColors.primary)
            }

            switch state {
            case .idle, .loading:
                ForEach(0..<3, id: \.self) { _ in
                    TransactionRow(transaction: .placeholder)
                }
                .redacted(reason: .placeholder)
            case .failed(let message):
                InlineErrorView(message: message, retry: retry)
                    .foregroundStyle(.secondary)
            case .loaded(let transactions) where transactions.isEmpty:
                Text("dashboard.noTransactions")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .padding(.vertical, 8)
            case .loaded(let transactions):
                ForEach(Array(transactions.enumerated()), id: \.element.id) { index, transaction in
                    if index > 0 { Divider() }
                    TransactionRow(transaction: transaction)
                }
            }
        }
        .cardStyle()
    }
}
