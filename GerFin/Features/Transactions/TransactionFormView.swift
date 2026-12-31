import SwiftUI

struct TransactionFormView: View {
    @Bindable var model: TransactionFormModel
    let onDelete: (() -> Void)?
    @Binding var activeAmount: AmountTarget?
    var descriptionFocus: FocusState<Bool>.Binding
    @State private var confirmsDelete = false
    @State private var showsCategoryPicker = false

    private var accountName: String {
        model.accounts.first { $0.id == model.accountId }?.name ?? ""
    }

    var body: some View {
        if model.isAvailable {
            VStack(alignment: .leading, spacing: 20) {
                AccountPickerRow(
                    title: "transactions.account", accounts: model.accounts, selection: $model.accountId,
                    identifier: "transaction.account", uses: model.accountUses)
                AmountDisplay(
                    text: model.amountText, currency: model.currency, isActive: activeAmount == .amount,
                    identifier: "transaction.amount"
                ) {
                    descriptionFocus.wrappedValue = false
                    activeAmount = .amount
                }
                VStack(alignment: .leading, spacing: 10) {
                    HStack(alignment: .firstTextBaseline) {
                        Text("transactions.category")
                            .font(.subheadline.weight(.semibold))
                        Spacer()
                        Text("transactions.category.mostUsed \(accountName)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    CategoryGrid(categories: model.topCategories, selection: $model.categoryId) {
                        descriptionFocus.wrappedValue = false
                        showsCategoryPicker = true
                    }
                    .disabled(model.isDebtLinked)
                    if let name = model.debtPersonName {
                        Text("debts.linkedNote \(name)")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .accessibilityIdentifier("transaction.debtNote")
                    }
                }
                DateQuickRow(date: $model.date, latestDate: model.latestDate, now: .now)
                MoreDetailsSection(
                    description: $model.description, descriptionFocus: descriptionFocus,
                    isExcludedFromReports: model.isDebtLinked ? nil : $model.isExcludedFromReports,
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
            .sheet(isPresented: $showsCategoryPicker) {
                CategoryPickerSheet(groups: model.categoryGroups, selection: $model.categoryId)
            }
        } else if !model.isEditing {
            Text("transactions.notAvailable")
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity)
        }
    }
}
