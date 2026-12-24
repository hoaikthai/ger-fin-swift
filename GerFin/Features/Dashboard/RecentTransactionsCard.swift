import SwiftUI

struct RecentTransactionsCard: View {
    /// `nil` while setting up (placeholder rows).
    let items: [TransactionItem]?
    let onSelect: (String) -> Void
    let onViewAll: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("dashboard.recentTransactions")
                    .font(.headline)
                Spacer()
                Button("dashboard.viewAll", action: onViewAll)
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
                        Button {
                            onSelect(item.id)
                        } label: {
                            TransactionRow(item: item)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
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
