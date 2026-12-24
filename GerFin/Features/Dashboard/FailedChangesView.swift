import SwiftUI

struct FailedChangesView: View {
    @State private var model: FailedChangesModel
    @Environment(\.dismiss) private var dismiss

    init(model: FailedChangesModel) {
        _model = State(initialValue: model)
    }

    var body: some View {
        NavigationStack {
            List {
                if let message = model.errorMessage {
                    Text(message).foregroundStyle(AppColors.expense)
                }
                ForEach(model.changes) { change in
                    VStack(alignment: .leading, spacing: 8) {
                        Text(change.title).font(.subheadline.weight(.medium))
                        Text(change.message).font(.footnote).foregroundStyle(.secondary)
                        if let detail = change.detail {
                            Text(detail).font(.caption2).foregroundStyle(.tertiary)
                        }
                        HStack {
                            Button("sync.retry") { model.retry(change) }
                            Spacer()
                            Button("sync.discard", role: .destructive) { model.discard(change) }
                        }
                        .buttonStyle(.borderless)
                        .font(.footnote.bold())
                    }
                    .padding(.vertical, 4)
                }
            }
            .navigationTitle("sync.failedTitle")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("sync.done") { dismiss() }
                }
            }
            .task { model.reload() }
            .onChange(of: model.changes.isEmpty) { _, empty in if empty { dismiss() } }
        }
    }
}
