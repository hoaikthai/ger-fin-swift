import SwiftUI

struct TransferFormView: View {
    @Bindable var model: TransferFormModel
    @Binding var activeAmount: AmountTarget?
    var descriptionFocus: FocusState<Bool>.Binding

    var body: some View {
        if model.accounts.isEmpty {
            Text("transactions.notAvailable")
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity)
        } else if !model.isAvailable {
            Text("transactions.transferNeedsTwoAccounts")
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity)
        } else {
            VStack(alignment: .leading, spacing: 16) {
                AmountDisplay(
                    text: model.amountText, currency: model.fromCurrency, isActive: activeAmount == .amount,
                    identifier: "transaction.amount"
                ) { activate(.amount) }
                accountPicker("transactions.from", accounts: model.accounts, selection: $model.fromAccountId)
                accountPicker("transactions.to", accounts: model.toAccounts, selection: $model.toAccountId)
                if model.needsReceivedAmount {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("transactions.received")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        AmountDisplay(
                            text: model.receivedText, currency: model.toCurrency,
                            isActive: activeAmount == .received, identifier: "transaction.received",
                            label: "transactions.received"
                        ) { activate(.received) }
                    }
                }
                MoreDetailsSection(
                    description: $model.description, descriptionFocus: descriptionFocus, date: $model.date, latestDate: model.latestDate,
                    events: model.eventOptions, eventId: $model.selectedEventId,
                    descriptionError: model.descriptionError)
            }
        }
    }

    private func activate(_ target: AmountTarget) {
        descriptionFocus.wrappedValue = false
        activeAmount = target
    }

    private func accountPicker(
        _ title: LocalizedStringKey, accounts: [AccountDTO],
        selection: Binding<String?>
    ) -> some View {
        LabeledContent(title) {
            Picker(title, selection: selection) {
                Text("transactions.selectAccount").tag(String?.none)
                ForEach(accounts, id: \.id) { account in
                    Text(account.name).tag(Optional(account.id))
                }
            }
            .labelsHidden()
        }
    }
}
