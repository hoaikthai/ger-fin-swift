import SwiftUI

struct EmojiPicker: View {
    private let current: String?
    private let onPick: (String) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var other = ""

    init(current: String?, onPick: @escaping (String) -> Void) {
        self.current = current
        self.onPick = onPick
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 20) {
                    searchField
                    otherField
                    ForEach(EmojiCatalog.search(query)) { section in
                        sectionView(section)
                    }
                }
                .padding()
            }
            .navigationTitle("emoji.title")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("emoji.cancel") { dismiss() }
                        .accessibilityIdentifier("emoji.cancel")
                }
            }
        }
    }

    private var searchField: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.secondary)
            TextField("emoji.search", text: $query)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .accessibilityIdentifier("emoji.search")
        }
        .padding(10)
        .background(.quaternary, in: RoundedRectangle(cornerRadius: 10))
    }

    private var otherField: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                TextField("emoji.other", text: $other)
                    .accessibilityIdentifier("emoji.other")
                    .onChange(of: other) { _, newValue in
                        let filtered = EmojiRule.lastEmoji(in: newValue) ?? ""
                        if filtered != newValue { other = filtered }
                    }
                if EmojiRule.normalized(other) != nil {
                    Button("emoji.confirm") { pick(other) }
                        .buttonStyle(.borderedProminent)
                        .accessibilityIdentifier("emoji.confirm")
                }
            }
            .textFieldStyle(.roundedBorder)
            Text("emoji.otherHint")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
    }

    private func sectionView(_ section: EmojiSection) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(section.title)
                .font(.headline)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 44), spacing: 8)], spacing: 8) {
                ForEach(section.emoji, id: \.self) { emoji in
                    Button {
                        pick(emoji)
                    } label: {
                        Text(emoji)
                            .font(.title)
                            .frame(width: 44, height: 44)
                            .background(
                                emoji == current ? Color.accentColor.opacity(0.25) : Color.clear,
                                in: RoundedRectangle(cornerRadius: 10)
                            )
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("emoji.cell.\(emoji)")
                }
            }
        }
    }

    private func pick(_ emoji: String) {
        guard let value = EmojiRule.normalized(emoji) else { return }
        onPick(value)
        dismiss()
    }
}
