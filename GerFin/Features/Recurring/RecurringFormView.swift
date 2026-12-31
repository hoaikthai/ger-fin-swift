import SwiftUI

struct RecurringFormView: View {
    @State private var model: RecurringFormModel
    @State private var confirmsDelete = false
    @State private var showsPad = false
    @FocusState private var isDescriptionFocused: Bool
    @Environment(\.dismiss) private var dismiss

    init(model: RecurringFormModel) {
        _model = State(initialValue: model)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    AmountDisplay(
                        text: model.amountText, currency: model.currency, isActive: showsPad,
                        identifier: "recurring.amount"
                    ) {
                        isDescriptionFocused = false
                        showsPad = true
                    }
                    TextField("transactions.description", text: $model.description)
                        .focused($isDescriptionFocused)
                        .accessibilityIdentifier("recurring.description")
                    if let descriptionError = model.descriptionError {
                        Text(descriptionError)
                            .font(.footnote)
                            .foregroundStyle(AppColors.expense)
                    }
                    Picker("transactions.category", selection: $model.categoryId) {
                        ForEach(model.categories) { Text($0.name).tag(Optional($0.id)) }
                    }
                    Picker("transactions.account", selection: $model.accountId) {
                        ForEach(model.accounts, id: \.id) { Text($0.name).tag(Optional($0.id)) }
                    }
                }
                Section {
                    Toggle("transactions.excludeFromReports", isOn: $model.isExcludedFromReports)
                        .accessibilityIdentifier("recurring.excludeFromReports")
                } footer: {
                    Text("transactions.excludeFromReports.footer")
                }
                Section {
                    Picker("transactions.repeat", selection: $model.frequency) {
                        ForEach(RecurrenceFrequency.allCases, id: \.self) {
                            Text(MoreDetailsSection.title($0)).tag($0)
                        }
                    }
                    .accessibilityIdentifier("recurring.frequency")
                    LabeledContent("recurring.startDate") {
                        Text(
                            model.startDate.formatted(
                                Date.FormatStyle(
                                    date: .abbreviated, time: .omitted,
                                    timeZone: BudgetPeriod.utc.timeZone)))
                    }
                    .accessibilityIdentifier("recurring.startDate")
                    endDateRows
                } footer: {
                    Text("recurring.futureOnly")
                }
                Section {
                    if model.isActive {
                        Button("recurring.pause") { close(if: model.pause()) }
                            .accessibilityIdentifier("recurring.pause")
                    } else {
                        Button("recurring.resume") { close(if: model.resume()) }
                            .disabled(!model.canResume)
                            .accessibilityIdentifier("recurring.resume")
                    }
                } footer: {
                    if !model.isActive, let reason = model.resumeBlockedReason {
                        Text(reason)
                    }
                }
                Section {
                    Button("recurring.delete", role: .destructive) { confirmsDelete = true }
                        .accessibilityIdentifier("recurring.delete")
                        .confirmationDialog(
                            "recurring.delete.confirm", isPresented: $confirmsDelete,
                            titleVisibility: .visible
                        ) {
                            Button("recurring.delete", role: .destructive) { close(if: model.delete()) }
                                .accessibilityIdentifier("recurring.deleteConfirm")
                        }
                }
            }
            .safeAreaInset(edge: .bottom) {
                if showsPad {
                    NumberPad(wholeOnly: model.isWholeOnly) { model.apply($0) }
                }
            }
            .onChange(of: isDescriptionFocused) { _, focused in
                if focused { showsPad = false }
            }
            .navigationTitle("recurring.title")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("transactions.cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("transactions.save") { close(if: model.save()) }
                        .disabled(!model.canSave)
                        .accessibilityIdentifier("recurring.save")
                }
            }
            .task { model.load() }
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

    @ViewBuilder
    private var endDateRows: some View {
        if let selected = model.endDate {
            DatePicker(
                "transactions.endDate", selection: Binding(get: { selected }, set: { model.endDate = $0 }),
                in: model.minimumEndDate..., displayedComponents: .date
            )
            .accessibilityIdentifier("recurring.endDate")
            Button("transactions.endDate.remove", role: .destructive) { model.endDate = nil }
        } else {
            Button("transactions.endDate.add") { model.addEndDate() }
                .accessibilityIdentifier("recurring.endDate")
        }
        if let error = model.endDateError {
            Text(error)
                .font(.footnote)
                .foregroundStyle(.red)
        }
    }

    private func close(if closes: Bool) {
        if closes { dismiss() }
    }
}
