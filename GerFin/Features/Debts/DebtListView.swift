import SwiftUI

struct DebtListView: View {
    @State private var model: DebtListModel
    @State private var showsForm = false
    @State private var repaying: DebtBalance?
    @State private var historyPersonId: String?
    private let form: () -> DebtFormView
    private let repayment: (DebtBalance) -> RepaymentView
    private let history: (String) -> DebtHistoryView

    init(
        model: DebtListModel, form: @escaping () -> DebtFormView,
        repayment: @escaping (DebtBalance) -> RepaymentView,
        history: @escaping (String) -> DebtHistoryView
    ) {
        _model = State(initialValue: model)
        self.form = form
        self.repayment = repayment
        self.history = history
    }

    var body: some View {
        Group {
            if model.isEmpty, model.errorMessage == nil {
                ContentUnavailableView {
                    Label("debts.empty.title", systemImage: "person.2")
                } description: {
                    Text("debts.empty.message")
                }
            } else {
                List {
                    if let message = model.errorMessage {
                        Text(message)
                            .font(.subheadline)
                            .foregroundStyle(AppColors.expense)
                    }
                    if !model.owedToYou.isEmpty {
                        Section("debts.section.owedToYou") { rows(model.owedToYou) }
                    }
                    if !model.youOwe.isEmpty {
                        Section("debts.section.youOwe") { rows(model.youOwe) }
                    }
                    if !model.settled.isEmpty {
                        Section {
                            Toggle("debts.showSettled", isOn: $model.showsSettled)
                                .accessibilityIdentifier("debts.showSettled")
                            rows(model.visibleSettled)
                        }
                    }
                }
                .accessibilityIdentifier("debts.list")
            }
        }
        .navigationTitle("debts.title")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    showsForm = true
                } label: {
                    Label("debts.add", systemImage: "plus")
                }
                .accessibilityIdentifier("debts.add")
            }
        }
        .sheet(isPresented: $showsForm) { form() }
        .sheet(item: $repaying) { balance in repayment(balance) }
        .navigationDestination(item: $historyPersonId) { history($0) }
        .task { model.load() }
        .onChange(of: model.revision) { model.load() }
    }

    private func rows(_ items: [DebtBalance]) -> some View {
        ForEach(items) { balance in
            Button {
                repaying = balance
            } label: {
                DebtRow(balance: balance)
            }
            .buttonStyle(.plain)
            .disabled(balance.amount == 0)
            .swipeActions {
                Button {
                    historyPersonId = balance.person.id
                } label: {
                    Label("debts.history", systemImage: "clock.arrow.circlepath")
                }
                .tint(.indigo)
            }
            .contextMenu {
                Button {
                    historyPersonId = balance.person.id
                } label: {
                    Label("debts.history", systemImage: "clock.arrow.circlepath")
                }
            }
        }
    }
}

private struct DebtRow: View {
    let balance: DebtBalance

    var body: some View {
        HStack {
            Text(balance.person.name)
                .font(.subheadline.weight(.medium))
                .lineLimit(1)
            Spacer(minLength: 8)
            Text(Formatters.currency(abs(balance.amount), code: balance.currency))
                .font(.subheadline.bold())
                .foregroundStyle(color)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("debts.row.\(balance.id)")
    }

    private var color: Color {
        if balance.amount > 0 { return AppColors.income }
        return balance.amount < 0 ? AppColors.expense : .secondary
    }
}
