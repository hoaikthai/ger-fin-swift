import SwiftUI

struct DebtHistoryView: View {
    @State private var model: DebtHistoryModel
    @State private var pendingDelete: DebtEntryDTO?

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
                    .swipeActions(allowsFullSwipe: false) {
                        Button(role: .destructive) {
                            pendingDelete = entry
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
        .confirmationDialog(
            Text(deleteTitle),
            isPresented: Binding(
                get: { pendingDelete != nil },
                set: { if !$0 { pendingDelete = nil } }
            ), titleVisibility: .visible, presenting: pendingDelete
        ) { entry in
            Button("common.delete", role: .destructive) { _ = model.delete(entry.id) }
                .accessibilityIdentifier("debts.history.deleteConfirm")
        }
    }

    private var deleteTitle: LocalizedStringKey {
        pendingDelete?.transactionId == nil ? "debts.history.deleteConfirm" : "debts.history.deleteLinkedConfirm"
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
