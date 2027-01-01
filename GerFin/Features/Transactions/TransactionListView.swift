import SwiftUI

struct TransactionListView: View {
    @State private var model: TransactionListModel
    @State private var route: TransactionSheetRoute?
    @State private var pendingDelete: TransactionItem?
    @State private var showsMonthPicker = false
    private let sheet: (TransactionSheetRoute) -> TransactionSheet

    init(model: TransactionListModel, sheet: @escaping (TransactionSheetRoute) -> TransactionSheet) {
        _model = State(initialValue: model)
        self.sheet = sheet
    }

    private var deleteTitle: LocalizedStringKey {
        pendingDelete?.isTransfer == true ? "transactions.deleteTransferConfirm" : "transactions.deleteConfirm"
    }

    var body: some View {
        List {
            Section {
                monthSwitcher
                if !model.chips.isEmpty {
                    AccountChipsRow(
                        chips: model.chips, selectedId: model.selectedAccountId,
                        onSelect: { model.select(account: $0) }
                    )
                    .listRowInsets(EdgeInsets())
                }
                if let balance = model.selectedBalance {
                    LabeledContent(
                        "transactions.accountBalance",
                        value: Formatters.currency(balance.amount, code: balance.currency))
                }
                if let message = model.errorMessage {
                    Text(message)
                        .font(.subheadline)
                        .foregroundStyle(AppColors.expense)
                }
            }
            if model.sections.isEmpty {
                Text("transactions.emptyMonth")
                    .foregroundStyle(.secondary)
            }
            ForEach(model.sections) { section in
                Section {
                    ForEach(section.items) { item in
                        Button {
                            route = .edit(item.id)
                        } label: {
                            TransactionRow(item: item)
                        }
                        .buttonStyle(.plain)
                        .swipeActions {
                            Button("transactions.delete", role: .destructive) { pendingDelete = item }
                        }
                    }
                } header: {
                    Text(section.id, format: .dateTime.weekday(.abbreviated).day().month(.abbreviated))
                        .textCase(nil)
                }
            }
        }
        .contentMargins(.bottom, 88, for: .scrollContent)
        .accessibilityIdentifier("transactions.list")
        .overlay(alignment: .bottomTrailing) {
            AddTransactionButton(identifier: "transactions.add") { route = .new(.expense) }
        }
        .navigationTitle("transactions.title")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { model.appear() }
        .onDisappear { model.disappear() }
        .onChange(of: model.revision) { model.revisionChanged() }
        .sheet(item: $route) { sheet($0) }
        .sheet(isPresented: $showsMonthPicker) {
            MonthPickerSheet(model: model)
        }
        .confirmationDialog(
            Text(deleteTitle),
            isPresented: Binding(
                get: { pendingDelete != nil },
                set: { if !$0 { pendingDelete = nil } }
            ), titleVisibility: .visible, presenting: pendingDelete
        ) { item in
            Button("transactions.delete", role: .destructive) { model.delete(item.id) }
                .accessibilityIdentifier("transaction.deleteConfirm")
        }
    }

    private var monthSwitcher: some View {
        HStack {
            Button {
                model.previousMonth()
            } label: {
                Image(systemName: "chevron.left")
            }
            .accessibilityLabel(Text("transactions.previousMonth"))
            .accessibilityIdentifier("transactions.previousMonth")
            Spacer()
            monthTitle
            Spacer()
            Button {
                model.nextMonth()
            } label: {
                Image(systemName: "chevron.right")
            }
            .disabled(!model.canGoForward)
            .accessibilityLabel(Text("transactions.nextMonth"))
            .accessibilityIdentifier("transactions.nextMonth")
        }
        .buttonStyle(.borderless)
    }

    private var monthTitle: some View {
        Button {
            showsMonthPicker = true
        } label: {
            HStack(spacing: 6) {
                Text(model.month, format: .dateTime.month(.wide).year())
                    .font(.headline)
                Image(systemName: "chevron.down")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(AppColors.primary)
            }
        }
        .accessibilityLabel(Text(model.month, format: .dateTime.month(.wide).year()))
        .accessibilityHint(Text("transactions.monthPicker.open"))
        .accessibilityIdentifier("transactions.monthTitle")
    }
}
