import SwiftUI

struct ShortcutLogListView: View {
    @State private var model: ShortcutLogListModel
    @State private var confirmsClear = false
    @Environment(\.scenePhase) private var scenePhase

    init(model: ShortcutLogListModel) {
        _model = State(initialValue: model)
    }

    var body: some View {
        Group {
            if model.isEmpty {
                ContentUnavailableView {
                    Label("shortcutLog.empty", systemImage: "list.bullet.rectangle")
                } description: {
                    Text("shortcutLog.intro")
                }
            } else {
                List {
                    Section {
                        Text("shortcutLog.intro")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets())
                    ForEach(model.days) { day in
                        Section(day.title) {
                            ForEach(day.entries) { row($0) }
                        }
                    }
                }
            }
        }
        .navigationTitle("shortcutLog.title")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("shortcutLog.clear", role: .destructive) { confirmsClear = true }
                    .tint(.red)
                    .disabled(model.isEmpty)
                    .accessibilityIdentifier("shortcutLog.clear")
            }
        }
        .onAppear { model.load() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { model.load() }
        }
        .confirmationDialog("shortcutLog.clear.confirm", isPresented: $confirmsClear, titleVisibility: .visible) {
            Button("shortcutLog.clear.action", role: .destructive) { model.clear() }
        } message: {
            Text("shortcutLog.clear.message")
        }
    }

    private func row(_ entry: ShortcutRunEntry) -> some View {
        NavigationLink {
            ShortcutLogEntryView(entry: entry, dateTime: model.dateTime(entry))
        } label: {
            HStack(spacing: 12) {
                ShortcutLogBadge(result: entry.result)
                VStack(alignment: .leading, spacing: 2) {
                    Text(ShortcutLogText.result(entry.result))
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(entry.result.isFailure ? Color.orange : Color.primary)
                        .lineLimit(2)
                    Text(model.meta(entry))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
        }
        .accessibilityIdentifier("shortcutLog.row")
    }
}
