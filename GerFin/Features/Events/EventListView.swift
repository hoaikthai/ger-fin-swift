import SwiftUI

struct EventListView: View {
    @State private var model: EventListModel
    @State private var showsForm = false
    @State private var selectedId: String?
    private let form: (EventDTO?) -> EventFormView
    private let detail: (String) -> EventDetailView

    init(
        model: EventListModel, form: @escaping (EventDTO?) -> EventFormView,
        detail: @escaping (String) -> EventDetailView
    ) {
        _model = State(initialValue: model)
        self.form = form
        self.detail = detail
    }

    var body: some View {
        Group {
            if model.isEmpty, model.errorMessage == nil {
                ContentUnavailableView {
                    Label("events.empty", systemImage: EventRow.symbol)
                } actions: {
                    Button("events.add") { showsForm = true }
                        .buttonStyle(.borderedProminent)
                }
            } else {
                List {
                    if let message = model.errorMessage {
                        Text(message)
                            .font(.subheadline)
                            .foregroundStyle(AppColors.expense)
                    }
                    if !model.active.isEmpty {
                        Section("events.section.active") { rows(model.active) }
                    }
                    if !model.archived.isEmpty {
                        Section("events.section.archived") { rows(model.archived) }
                    }
                }
                .accessibilityIdentifier("events.list")
            }
        }
        .navigationTitle("events.title")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    showsForm = true
                } label: {
                    Image(systemName: "plus")
                }
                .accessibilityLabel(Text("events.add"))
                .accessibilityIdentifier("events.add")
            }
        }
        .task { model.load() }
        .onChange(of: model.revision) { model.load() }
        .sheet(isPresented: $showsForm) { form(nil) }
        .navigationDestination(item: $selectedId) { detail($0) }
    }

    private func rows(_ items: [EventRowItem]) -> some View {
        ForEach(items) { item in
            EventRow(item: item) { selectedId = item.id }
        }
    }
}

private struct EventRow: View {
    static let symbol = "airplane"

    let item: EventRowItem
    let onSelect: () -> Void

    var body: some View {
        Button(action: onSelect) {
            HStack(spacing: 12) {
                Image(systemName: Self.symbol)
                    .foregroundStyle(AppColors.primary)
                    .frame(width: 36, height: 36)
                    .background(AppColors.primary.opacity(0.1), in: RoundedRectangle(cornerRadius: 8))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.name)
                        .font(.subheadline.weight(.medium))
                        .lineLimit(1)
                    if let range = item.dateRange {
                        Text("\(Formatters.date(range.lowerBound)) – \(Formatters.date(range.upperBound))")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Text("events.transactionCount \(item.transactionCount)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 8)
                Text(Formatters.currency(item.spent, code: item.currency))
                    .font(.subheadline.bold())
                    .foregroundStyle(AppColors.expense)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("events.row")
    }
}
