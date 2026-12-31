import SwiftUI

struct DebtHistoryView: View {
    @State private var model: DebtHistoryModel

    init(model: DebtHistoryModel) {
        _model = State(initialValue: model)
    }

    var body: some View {
        List {
            if let message = model.errorMessage {
                Text(message)
                    .font(.subheadline)
                    .foregroundStyle(AppColors.expense)
            }
            if model.entries.isEmpty {
                Text("debts.history.empty")
                    .foregroundStyle(.secondary)
            }
            ForEach(model.entries, id: \.id) { entry in
                DebtHistoryRow(entry: entry, kind: model.kindLabel(entry.kind), title: model.title(for: entry))
                    .swipeActions {
                        Button(role: .destructive) {
                            _ = model.delete(entry.id)
                        } label: {
                            Label("common.delete", systemImage: "trash")
                        }
                    }
            }
        }
        .accessibilityIdentifier("debts.history")
        .navigationTitle(model.personName)
        .navigationBarTitleDisplayMode(.inline)
        .task { model.load() }
        .onChange(of: model.revision) { model.load() }
    }
}

private struct DebtHistoryRow: View {
    let entry: DebtEntryDTO
    let kind: String
    let title: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(kind)
                    .font(.subheadline.weight(.medium))
                Spacer(minLength: 8)
                Text(Formatters.currency(entry.amount, code: entry.currency))
                    .font(.subheadline.bold())
            }
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(2)
            Text(entry.entryDate, format: .dateTime.day().month(.abbreviated).year())
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("debts.history.row.\(entry.id)")
    }
}
