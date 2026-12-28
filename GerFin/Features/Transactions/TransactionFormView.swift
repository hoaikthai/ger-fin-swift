import SwiftUI

struct TransactionFormView: View {
    @Bindable var model: TransactionFormModel
    let onDelete: (() -> Void)?
    @State private var confirmsDelete = false

    var body: some View {
        if model.isAvailable {
            VStack(alignment: .leading, spacing: 20) {
                AmountField(text: $model.amountText, currency: model.currency, focusOnAppear: !model.isEditing)
                CategoryGrid(categories: model.categories, selection: $model.categoryId)
                MoreDetailsSection(
                    description: $model.description, date: $model.date, latestDate: model.latestDate,
                    accounts: model.accounts, accountId: $model.accountId,
                    isExcludedFromReports: $model.isExcludedFromReports,
                    events: model.eventOptions, eventId: $model.selectedEventId,
                    repeatFrequency: model.showsRepeat ? $model.repeatFrequency : nil,
                    endDate: model.showsRepeat ? $model.endDate : nil,
                    nextDueDate: model.nextDueDate, repeatError: model.repeatError,
                    descriptionError: model.descriptionError,
                    expanded: model.isEditing)
                if let onDelete {
                    Button("transactions.delete", role: .destructive) { confirmsDelete = true }
                        .frame(maxWidth: .infinity)
                        .padding(.top, 8)
                        .accessibilityIdentifier("transaction.delete")
                        .confirmationDialog(
                            "transactions.deleteConfirm", isPresented: $confirmsDelete,
                            titleVisibility: .visible
                        ) {
                            Button("transactions.delete", role: .destructive, action: onDelete)
                                .accessibilityIdentifier("transaction.deleteConfirm")
                        }
                }
            }
        } else if !model.isEditing {
            Text("transactions.notAvailable")
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity)
        }
    }
}
