import SwiftUI

struct TransactionSheet: View {
    @State private var model: TransactionSheetModel
    @State private var activeAmount: AmountTarget?
    @FocusState private var isDescriptionFocused: Bool
    @Environment(\.dismiss) private var dismiss
    private let ruleForm: ((String, String?) -> CategoryRuleFormView)?

    init(
        route: TransactionSheetRoute, reader: LocalReader, repository: TransactionRepository,
        recurring: RecurringRepository? = nil, ruleForm: ((String, String?) -> CategoryRuleFormView)? = nil
    ) {
        self.ruleForm = ruleForm
        _model = State(
            initialValue: TransactionSheetModel(
                route: route, reader: reader, repository: repository,
                recurring: recurring))
    }

    private var deleteAction: (() -> Void)? {
        guard model.isEditing else { return nil }
        return { close(if: model.deleteTransaction()) }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    if let transferDetail = model.transferDetail {
                        TransferDetailView(detail: transferDetail) { close(if: model.deleteTransfer()) }
                    } else {
                        if model.showsModePicker {
                            Picker(selection: $model.mode) {
                                ForEach(model.modes, id: \.self) { mode in
                                    Text(mode.title).tag(mode)
                                }
                            } label: {
                                Text("transactions.mode")
                            }
                            .pickerStyle(.segmented)
                            .labelsHidden()
                        }
                        if model.mode == .transfer {
                            TransferFormView(
                                model: model.transfer, activeAmount: $activeAmount,
                                descriptionFocus: $isDescriptionFocused)
                        } else {
                            TransactionFormView(
                                model: model.form, ruleForm: ruleForm, onDelete: deleteAction, activeAmount: $activeAmount,
                                descriptionFocus: $isDescriptionFocused)
                        }
                    }
                }
                .padding(16)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(AppColors.background)
            .safeAreaInset(edge: .bottom) {
                if let activeAmount, let wholeOnly = model.isWholeOnly(for: activeAmount) {
                    NumberPad(wholeOnly: wholeOnly) { model.apply($0, to: activeAmount) }
                }
            }
            .onChange(of: isDescriptionFocused) { _, focused in
                if focused { activeAmount = nil }
            }
            .navigationTitle(model.isEditing ? "transactions.edit" : "transactions.new")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("transactions.cancel") { dismiss() }
                }
                if model.showsSave {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("transactions.save") { close(if: model.save()) }
                            .disabled(!model.canSave)
                            .accessibilityIdentifier("transaction.save")
                    }
                }
            }
            .alert(
                Text(model.alertMessage ?? ""),
                isPresented: Binding(
                    get: { model.isAlertShown },
                    set: { if !$0 { close(if: model.dismissAlert()) } }
                )
            ) {
                Button("common.dismiss", role: .cancel) {}
            }
        }
        .onAppear {
            model.load()
            activeAmount = model.initialAmountTarget
        }
    }

    private func close(if closes: Bool) {
        if closes { dismiss() }
    }
}
