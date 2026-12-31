import SwiftUI

struct RepaymentView: View {
    @State private var model: RepaymentModel
    @State private var showsPad = false
    @FocusState private var isDescriptionFocused: Bool
    @Environment(\.dismiss) private var dismiss

    init(model: RepaymentModel) {
        _model = State(initialValue: model)
    }

    var body: some View {
        NavigationStack {
            Form {
                if let message = model.noAccountMessage {
                    Section {
                        Text(message)
                            .font(.subheadline)
                            .accessibilityIdentifier("debts.repayment.noAccount")
                    }
                } else {
                    Section {
                        Text(model.openBalanceText)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .accessibilityIdentifier("repayment.openBalance")
                        AmountDisplay(
                            text: model.amountText, currency: model.currency, isActive: showsPad,
                            identifier: "debts.repayment.amount"
                        ) {
                            isDescriptionFocused = false
                            showsPad = true
                        }
                    }
                    Section {
                        AccountPickerRow(
                            title: "debts.form.account", accounts: model.accounts,
                            selection: $model.accountId, identifier: "debts.repayment.account")
                        DateQuickRow(date: $model.date, latestDate: model.latestDate, now: .now)
                        TextField("debts.form.description", text: $model.description)
                            .focused($isDescriptionFocused)
                            .accessibilityIdentifier("debts.repayment.description")
                        if let error = model.descriptionError {
                            Text(error)
                                .font(.footnote)
                                .foregroundStyle(AppColors.expense)
                        }
                    }
                }
            }
            .safeAreaInset(edge: .bottom) {
                if showsPad, model.hasAccount {
                    NumberPad(wholeOnly: model.isWholeOnly) { model.apply($0) }
                }
            }
            .onChange(of: isDescriptionFocused) { _, focused in
                if focused { showsPad = false }
            }
            .navigationTitle(model.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("transactions.cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("transactions.save") {
                        if model.save() { dismiss() }
                    }
                    .disabled(!model.canSave)
                    .accessibilityIdentifier("debts.repayment.save")
                }
            }
            .alert(
                Text(model.errorMessage ?? ""),
                isPresented: Binding(
                    get: { model.errorMessage != nil },
                    set: { if !$0 { model.dismissError() } }
                )
            ) {
                Button("common.dismiss", role: .cancel) {}
            }
        }
    }
}
