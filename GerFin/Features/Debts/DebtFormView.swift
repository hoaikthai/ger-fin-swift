import SwiftUI

struct DebtFormView: View {
    @State private var model: DebtFormModel
    @State private var showsPad = true
    @FocusState private var focusedField: Field?
    @Environment(\.dismiss) private var dismiss

    private enum Field {
        case person
        case description
    }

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
                    AmountDisplay(
                        text: model.amountText, currency: model.activeCurrency, isActive: showsPad,
                        identifier: "debts.form.amount"
                    ) {
                        focusedField = nil
                        showsPad = true
                    }
                }
                Section {
                    TextField("debts.form.person", text: $model.personQuery)
                        .textInputAutocapitalization(.words)
                        .autocorrectionDisabled()
                        .focused($focusedField, equals: .person)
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
                        .focused($focusedField, equals: .description)
                        .accessibilityIdentifier("debts.form.description")
                    if let error = model.descriptionError {
                        Text(error)
                            .font(.footnote)
                            .foregroundStyle(AppColors.expense)
                    }
                }
            }
            .safeAreaInset(edge: .bottom) {
                if showsPad {
                    NumberPad(wholeOnly: model.isWholeOnly) { model.apply($0) }
                }
            }
            .onChange(of: focusedField) { _, field in
                if field != nil { showsPad = false }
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
