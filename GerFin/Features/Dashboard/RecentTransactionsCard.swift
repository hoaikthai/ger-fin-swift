import SwiftUI

struct RecentTransactionsCard: View {
    /// `nil` while setting up (placeholder rows).
    let items: [TransactionItem]?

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

            if let items {
                if items.isEmpty {
                    Text("dashboard.noTransactions")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .padding(.vertical, 8)
                } else {
                    ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                        if index > 0 { Divider() }
                        TransactionRow(item: item)
                    }
                }
            } else {
                ForEach(0..<3, id: \.self) { _ in
                    TransactionRow(item: .placeholder)
                }
                .redacted(reason: .placeholder)
            }
        }
        .cardStyle()
    }
}
