import SwiftUI

struct EventDetailView: View {
    @State private var model: EventDetailModel
    @State private var route: TransactionSheetRoute?
    @State private var showsForm = false
    @Environment(\.dismiss) private var dismiss
    private let form: (EventDTO?) -> EventFormView
    private let sheet: (TransactionSheetRoute) -> TransactionSheet

    init(
        model: EventDetailModel, form: @escaping (EventDTO?) -> EventFormView,
        sheet: @escaping (TransactionSheetRoute) -> TransactionSheet
    ) {
        _model = State(initialValue: model)
        self.form = form
        self.sheet = sheet
    }

    var body: some View {
        List {
            if let message = model.errorMessage {
                Text(message)
                    .font(.subheadline)
                    .foregroundStyle(AppColors.expense)
            }
            if let figures = model.figures {
                Section {
                    figure("events.spent", figures.spent, AppColors.expense, "event.spent", figures.isApproximate)
                    figure("events.income", figures.income, AppColors.income, "event.income", figures.isApproximate)
                    figure(
                        "events.net", figures.net, figures.net < 0 ? AppColors.expense : AppColors.income,
                        "event.net", figures.isApproximate)
                }
            }
            if model.days.isEmpty {
                Text("events.noTransactions")
                    .foregroundStyle(.secondary)
            }
            ForEach(model.days) { day in
                Section {
                    ForEach(day.items) { item in
                        Button {
                            route = .edit(item.id)
                        } label: {
                            TransactionRow(item: item)
                        }
                        .buttonStyle(.plain)
                    }
                } header: {
                    Text(day.id, format: .dateTime.weekday(.abbreviated).day().month(.abbreviated))
                        .textCase(nil)
                }
            }
        }
        .accessibilityIdentifier("event.detail")
        .navigationTitle(model.event.map { "\(model.icon) \($0.name)" } ?? "")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    showsForm = true
                } label: {
                    Image(systemName: "pencil")
                }
                .accessibilityLabel(Text("events.edit"))
                .disabled(model.event == nil)
                .accessibilityIdentifier("event.edit")
            }
        }
        .task { model.load() }
        .onChange(of: model.revision) {
            model.load()
            if model.event == nil { dismiss() }
        }
        .sheet(item: $route) { sheet($0) }
        .sheet(isPresented: $showsForm) { form(model.event) }
    }

    private func figure(
        _ title: LocalizedStringKey, _ amount: Decimal, _ color: Color, _ identifier: String, _ approximate: Bool
    ) -> some View {
        LabeledContent(title) {
            Text(Formatters.currency(amount, code: model.currency, approximate: approximate))
                .font(.subheadline.bold())
                .foregroundStyle(color)
                .accessibilityIdentifier(identifier)
        }
    }
}
