import SwiftUI
import UIKit
import UniformTypeIdentifiers

struct ShortcutLogEntryView: View {
    let entry: ShortcutRunEntry
    let dateTime: String
    @State private var copied = false

    var body: some View {
        List {
            Section {
                fact("shortcutLog.date", value: dateTime)
                fact("shortcutLog.action", value: ShortcutLogText.actionName(entry.action))
                fact(
                    "shortcutLog.account",
                    value: entry.accountName.isEmpty ? String(localized: "shortcutLog.account.unknown") : entry.accountName)
                fact(
                    "shortcutLog.result", value: ShortcutLogText.result(entry.result),
                    tint: entry.result.isFailure ? .orange : .primary)
            }
            Section {
                SelectableText(text: entry.input)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(12)
                    .background(AppColors.fieldFill, in: RoundedRectangle(cornerRadius: 10))
                    .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
                    .accessibilityIdentifier("shortcutLog.input")
            } header: {
                Text("shortcutLog.input")
            } footer: {
                Text("shortcutLog.input.hint")
            }
            Section {
                HStack(spacing: 12) {
                    Button {
                        copy()
                    } label: {
                        Label(
                            copied ? LocalizedStringKey("shortcutLog.copied") : "shortcutLog.copy",
                            systemImage: copied ? "checkmark" : "doc.on.doc"
                        )
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .accessibilityIdentifier("shortcutLog.copy")
                    ShareLink(item: entry.input) {
                        Label("shortcutLog.share", systemImage: "square.and.arrow.up")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .accessibilityIdentifier("shortcutLog.share")
                }
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets())
            }
        }
        .navigationTitle("shortcutLog.entry.title")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: copied) {
            guard copied else { return }
            try? await Task.sleep(for: .seconds(1.5))
            if !Task.isCancelled { copied = false }
        }
    }

    private func fact(_ label: LocalizedStringKey, value: String, tint: Color = .primary) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(label)
                .foregroundStyle(.secondary)
            Spacer(minLength: 8)
            Text(value)
                .foregroundStyle(tint)
                .multilineTextAlignment(.trailing)
        }
        .font(.subheadline)
        .accessibilityElement(children: .combine)
    }

    private func copy() {
        UIPasteboard.general.setItems([[UTType.plainText.identifier: entry.input]], options: [.localOnly: true])
        copied = true
        AccessibilityNotification.Announcement(String(localized: "shortcutLog.copied")).post()
    }
}
