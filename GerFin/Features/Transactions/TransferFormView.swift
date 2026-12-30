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
                AccountPickerRow(
                    title: "transactions.from", accounts: model.accounts, selection: $model.fromAccountId,
                    identifier: "transaction.from", showsPlaceholder: true,
                    uses: model.accountUses)
                AccountPickerRow(
                    title: "transactions.to", accounts: model.toAccounts, selection: $model.toAccountId,
                    identifier: "transaction.to", showsPlaceholder: true,
                    uses: model.accountUses)
                AmountDisplay(
                    text: model.amountText, currency: model.fromCurrency, isActive: activeAmount == .amount,
                    identifier: "transaction.amount"
                ) { activate(.amount) }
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
                if model.showsFee {
                    Toggle("transactions.transferFee", isOn: $model.hasFee)
                        .accessibilityIdentifier("transaction.fee.toggle")
                    if model.hasFee {
                        VStack(alignment: .leading, spacing: 4) {
                            AmountDisplay(
                                text: model.feeText, currency: model.fromCurrency, isActive: activeAmount == .fee,
                                identifier: "transaction.fee", label: "transactions.transferFee"
                            ) { activate(.fee) }
                            Text("transactions.transferFee.footer")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                DateQuickRow(date: $model.date, latestDate: model.latestDate, now: .now)
                MoreDetailsSection(
                    description: $model.description, descriptionFocus: descriptionFocus,
                    events: model.eventOptions, eventId: $model.selectedEventId,
                    descriptionError: model.descriptionError)
            }
            .onChange(of: model.hasFee) { _, hasFee in
                if hasFee {
                    activate(.fee)
                } else if activeAmount == .fee {
                    activeAmount = nil
                }
            }
        }
    }

    private func activate(_ target: AmountTarget) {
        descriptionFocus.wrappedValue = false
        activeAmount = target
    }
}
