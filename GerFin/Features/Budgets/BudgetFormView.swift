import SwiftUI

struct BudgetFormView: View {
    @State private var model: BudgetFormModel
    @State private var confirmsDelete = false
    @State private var showsPad: Bool
    @Environment(\.dismiss) private var dismiss

    init(model: BudgetFormModel) {
        _model = State(initialValue: model)
        _showsPad = State(initialValue: !model.isEditing)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("budgets.form.target", selection: $model.categoryId) {
                        Text("budgets.overall").tag(String?.none)
                        ForEach(model.targets, id: \.id) { Text($0.name).tag(String?.some($0.id)) }
                    }
                    .disabled(model.isEditing || model.isReadOnly)
                    .accessibilityIdentifier("budgets.form.target")
                    if model.isEditing {
                        LabeledContent("budgets.form.type") { Text(model.periodType.title) }
                            .accessibilityIdentifier("budgets.form.type")
                    } else {
                        Picker("budgets.form.type", selection: $model.periodType) {
                            ForEach(BudgetPeriodType.allCases, id: \.self) { type in
                                Text(type.title).tag(type)
                            }
                        }
                        .pickerStyle(.segmented)
                        .accessibilityIdentifier("budgets.form.type")
                    }
                }
                Section {
                    AmountDisplay(
                        text: model.amountText, currency: model.currency, isActive: showsPad,
                        identifier: "budgets.form.amount", label: "budgets.form.amount"
                    ) {
                        showsPad = true
                    }
                    .disabled(model.isReadOnly)
                } footer: {
                    if !model.isReadOnly, let message = model.validationMessage, !model.amountText.isEmpty {
                        Text(message)
                            .foregroundStyle(AppColors.expense)
                    }
                }
                if let endDate = model.editingEndDate {
                    Section {
                        LabeledContent("budgets.form.endDate") {
                            Text(
                                endDate.formatted(
                                    Date.FormatStyle(
                                        date: .abbreviated, time: .omitted,
                                        timeZone: BudgetPeriod.utc.timeZone)))
                        }
                    }
                } else if model.periodType == .custom && !model.isEditing {
                    Section {
                        DatePicker(
                            "budgets.form.endDate", selection: $model.endDate,
                            in: model.minimumEndDate..., displayedComponents: .date)
                    }
                }
                if model.showsRepeat {
                    Section {
                        Toggle("budgets.form.repeat", isOn: $model.isRepeating)
                            .disabled(model.isReadOnly)
                            .accessibilityIdentifier("budgets.form.repeat")
                    } footer: {
                        Text("budgets.form.repeat.footer")
                    }
                }
                if model.showsRollover {
                    Section {
                        Toggle("budgets.form.rollover", isOn: $model.rollover)
                            .disabled(model.isReadOnly)
                            .accessibilityIdentifier("budgets.form.rollover")
                    }
                }
                if model.isReadOnly {
                    Section {
                        Text("budgets.form.ended")
                            .foregroundStyle(.secondary)
                    }
                }
                if model.isEditing {
                    Section {
                        Button("budgets.delete", role: .destructive) { confirmsDelete = true }
                            .accessibilityIdentifier("budgets.form.delete")
                            .confirmationDialog(
                                "budgets.delete.confirm", isPresented: $confirmsDelete,
                                titleVisibility: .visible
                            ) {
                                Button("budgets.delete", role: .destructive) { close(if: model.delete()) }
                                    .accessibilityIdentifier("budgets.form.deleteConfirm")
                            }
                    }
                }
            }
            .safeAreaInset(edge: .bottom) {
                if showsPad, !model.isReadOnly {
                    NumberPad(wholeOnly: model.isWholeOnly) { model.apply($0) }
                }
            }
            .navigationTitle(model.isEditing ? "budgets.form.edit" : "budgets.form.new")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("transactions.cancel") { dismiss() }
                }
                if !model.isReadOnly {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("transactions.save") { close(if: model.save()) }
                            .disabled(!model.canSave)
                            .accessibilityIdentifier("budgets.form.save")
                    }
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

    private func close(if closes: Bool) {
        if closes { dismiss() }
    }
}

extension BudgetPeriodType {
    fileprivate var title: LocalizedStringKey {
        switch self {
        case .monthly: "budgets.type.monthly"
        case .yearly: "budgets.type.yearly"
        case .custom: "budgets.type.custom"
        }
    }
}
