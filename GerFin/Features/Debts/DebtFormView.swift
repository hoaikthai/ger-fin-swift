import SwiftUI

struct DebtFormView: View {
    @State private var model: DebtFormModel
    @Environment(\.dismiss) private var dismiss

    init(model: DebtFormModel) {
        _model = State(initialValue: model)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("debts.form.kind", selection: $model.kind) {
                        Text("debts.form.loan").tag(DebtKind.lent)
                        Text("debts.form.debt").tag(DebtKind.borrowed)
                    }
                    .pickerStyle(.segmented)
                    .accessibilityIdentifier("debts.form.kind")
                }
                Section {
                    AmountField(
                        text: $model.amountText, currency: model.activeCurrency,
                        identifier: "debts.form.amount", focusOnAppear: false)
                }
                Section {
                    TextField("debts.form.person", text: $model.personQuery)
                        .textInputAutocapitalization(.words)
                        .autocorrectionDisabled()
                        .accessibilityIdentifier("debts.form.person")
                    ForEach(model.personMatches, id: \.id) { person in
                        Button(person.name) { model.select(person) }
                            .accessibilityIdentifier("debts.form.match.\(person.id)")
                    }
                    if let error = model.personError {
                        Text(error)
                            .font(.footnote)
                            .foregroundStyle(AppColors.expense)
                    }
                }
                Section {
                    if !model.accounts.isEmpty {
                        Toggle("debts.form.createTransaction", isOn: $model.createsTransaction)
                            .accessibilityIdentifier("debts.form.createTransaction")
                    }
                    if model.createsTransaction {
                        AccountPickerRow(
                            title: "debts.form.account", accounts: model.accounts,
                            selection: $model.accountId, identifier: "debts.form.account")
                    } else {
                        Picker("debts.form.currency", selection: $model.currency) {
                            ForEach(model.currencyChoices, id: \.self) { code in
                                Text(code).tag(code)
                            }
                        }
                        .accessibilityIdentifier("debts.form.currency")
                    }
                }
                Section {
                    DateQuickRow(date: $model.date, latestDate: model.latestDate, now: .now)
                    TextField("debts.form.description", text: $model.description)
                        .accessibilityIdentifier("debts.form.description")
                    if let error = model.descriptionError {
                        Text(error)
                            .font(.footnote)
                            .foregroundStyle(AppColors.expense)
                    }
                }
            }
            .navigationTitle("debts.form.title")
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
                    .accessibilityIdentifier("debts.form.save")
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
