import SwiftUI

struct TransferFormView: View {
    @Bindable var model: TransferFormModel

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
                AmountField(text: $model.amountText, currency: model.fromCurrency)
                accountPicker("transactions.from", accounts: model.accounts, selection: $model.fromAccountId)
                accountPicker("transactions.to", accounts: model.toAccounts, selection: $model.toAccountId)
                if model.needsReceivedAmount {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("transactions.received")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        AmountField(
                            text: $model.receivedText, currency: model.toCurrency,
                            identifier: "transaction.received", focusOnAppear: false)
                    }
                }
                MoreDetailsSection(
                    description: $model.description, date: $model.date, latestDate: model.latestDate,
                    events: model.eventOptions, eventId: $model.selectedEventId,
                    descriptionError: model.descriptionError)
            }
        }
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
