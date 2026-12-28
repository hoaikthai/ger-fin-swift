import SwiftUI

struct ImportCategoriesView: View {
    let model: ImportFlowModel
    let reader: LocalReader

    @State private var categories: [CategoryDTO] = []

    var body: some View {
        List {
            ForEach(model.preview?.categories ?? []) { entry in
                Section {
                    rows(entry)
                }
            }
        }
        .navigationTitle("import.section.categories")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { load() }
    }

    @ViewBuilder private func rows(_ entry: ImportPreview.CategoryEntry) -> some View {
        let current = choice(for: entry)
        let sameType = categories.filter { $0.type == entry.type.rawValue }
        let createTag: CategoryChoice =
            if case .create = current { current } else { .create(parentId: entry.suggestedParentId) }
        Picker(
            selection: Binding(
                get: { current },
                set: { model.setCategory(entry.name, $0) }
            )
        ) {
            Text("import.category.create").tag(createTag)
            if !sameType.isEmpty {
                Section("import.category.existing") {
                    ForEach(Self.ordered(sameType, for: entry.name), id: \.id) { category in
                        Text(category.name).tag(CategoryChoice.existing(category.id))
                    }
                }
            }
        } label: {
            VStack(alignment: .leading, spacing: 2) {
                Text(entry.name)
                Text(entry.rowCount, format: .number)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .pickerStyle(.navigationLink)
        .disabled(!model.canEdit)
        .accessibilityIdentifier("import.category.row")
        if case .create(let parentId) = current {
            Picker(
                "import.category.parent",
                selection: Binding(
                    get: { parentId },
                    set: { model.setCategory(entry.name, .create(parentId: $0)) }
                )
            ) {
                Text("import.category.topLevel").tag(String?.none)
                ForEach(sameType.filter { $0.parentId == nil }, id: \.id) { category in
                    Text(category.name).tag(Optional(category.id))
                }
            }
            .pickerStyle(.navigationLink)
            .disabled(!model.canEdit)
            .accessibilityIdentifier("import.category.parent")
        }
    }

    private func choice(for entry: ImportPreview.CategoryEntry) -> CategoryChoice {
        model.decisions.categories[entry.name] ?? entry.choice
    }

    private func load() {
        do {
            categories = try reader.all(CategoryDTO.self)
                .filter { !$0.isTransferCategory }
                .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        } catch {
            categories = []
        }
    }

    static func ordered(_ categories: [CategoryDTO], for name: String) -> [CategoryDTO] {
        let target = Array(fold(name))
        let ranked = categories.map { category in
            (category: category, shared: zip(Array(fold(category.name)), target).prefix { $0 == $1 }.count)
        }
        return
            ranked
            .sorted { lhs, rhs in
                if lhs.shared != rhs.shared { return lhs.shared > rhs.shared }
                return lhs.category.name.localizedStandardCompare(rhs.category.name) == .orderedAscending
            }
            .map(\.category)
    }

    private static func fold(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
    }
}
