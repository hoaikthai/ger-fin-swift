import SwiftUI

struct TransferDetailView: View {
    let detail: TransferDetail
    let onDelete: () -> Void
    @State private var confirmsDelete = false

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(Formatters.currency(detail.amount, code: detail.currency))
                .font(.system(size: 34, weight: .bold, design: .rounded))
                .frame(maxWidth: .infinity)
            VStack(spacing: 12) {
                LabeledContent("transactions.from", value: detail.fromAccountName)
                LabeledContent("transactions.to", value: detail.toAccountName)
                if detail.receivedCurrency != detail.currency {
                    LabeledContent(
                        "transactions.received",
                        value: Formatters.currency(detail.receivedAmount, code: detail.receivedCurrency))
                }
                LabeledContent("transactions.date", value: Formatters.date(detail.date))
                LabeledContent("transactions.description", value: detail.description)
            }
            .cardStyle()
            Button("transactions.delete", role: .destructive) { confirmsDelete = true }
                .frame(maxWidth: .infinity)
                .accessibilityIdentifier("transaction.delete")
                .confirmationDialog(
                    "transactions.deleteTransferConfirm", isPresented: $confirmsDelete,
                    titleVisibility: .visible
                ) {
                    Button("transactions.delete", role: .destructive, action: onDelete)
                        .accessibilityIdentifier("transaction.deleteConfirm")
                }
        }
    }
}
