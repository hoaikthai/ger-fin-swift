import SwiftUI

struct RecurringListView: View {
    @State private var model: RecurringListModel
    @State private var editingId: RecurringRoute?
    private let form: (String) -> RecurringFormView

    init(model: RecurringListModel, form: @escaping (String) -> RecurringFormView) {
        _model = State(initialValue: model)
        self.form = form
    }

    var body: some View {
        Group {
            if model.isEmpty, model.errorMessage == nil {
                ContentUnavailableView("recurring.empty", systemImage: "repeat")
            } else {
                List {
                    if let message = model.errorMessage {
                        Text(message)
                            .font(.subheadline)
                            .foregroundStyle(AppColors.expense)
                    }
                    ForEach(model.sections) { section in
                        Section {
                            ForEach(section.rows) { row in
                                RecurringRow(item: row) { editingId = RecurringRoute(id: row.id) }
                            }
                        } header: {
                            Text(section.kind.title)
                        }
                    }
                }
                .accessibilityIdentifier("recurring.list")
            }
        }
        .navigationTitle("recurring.title")
        .navigationBarTitleDisplayMode(.inline)
        .task { model.load() }
        .onChange(of: model.revision) { model.load() }
        .sheet(item: $editingId) { form($0.id) }
    }
}

private struct RecurringRoute: Identifiable {
    let id: String
}

extension RecurringSectionKind {
    fileprivate var title: LocalizedStringKey {
        switch self {
        case .active: "recurring.section.active"
        case .ended: "recurring.section.ended"
        }
    }
}

private struct RecurringRow: View {
    let item: RecurringRowItem
    let onSelect: () -> Void

    private var color: Color { item.amount < 0 ? AppColors.expense : AppColors.income }

    var body: some View {
        Button(action: onSelect) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.description)
                        .font(.subheadline.weight(.medium))
                        .lineLimit(1)
                    HStack(spacing: 6) {
                        Text(caption)
                        SyncStatusMarker(status: item.syncStatus, pendingIdentifier: "recurring.pending")
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .labelStyle(.titleAndIcon)
                }
                Spacer(minLength: 8)
                Text(Formatters.signedCurrency(item.amount, code: item.currency, positive: item.amount > 0))
                    .font(.subheadline.bold())
                    .foregroundStyle(color)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("recurring.row")
    }

    private var caption: String {
        let frequency = item.frequency.map(MoreDetailsSection.title)
        let status: String
        switch item.status {
        case .next(let date): status = String(localized: "recurring.next \(Self.format(date))")
        case .paused: status = String(localized: "recurring.paused")
        case .ended(let date?): status = String(localized: "recurring.ended \(Self.format(date))")
        case .ended(nil): status = String(localized: "recurring.ended")
        }
        return [frequency, status].compactMap { $0 }.joined(separator: " · ")
    }

    private static func format(_ date: Date) -> String {
        Formatters.date(date, timeZone: BudgetPeriod.utc.timeZone)
    }
}
