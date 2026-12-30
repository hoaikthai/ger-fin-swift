import SwiftUI

struct ImportChoiceListView: View {
    enum Kind {
        case duplicates, unpaired
    }

    let model: ImportFlowModel
    let kind: Kind

    @State private var index: ImportListIndex?
    @State private var search = ""
    @State private var changedOnly = false

    private struct RowState {
        let isOn: Bool
        let isChanged: Bool
        let detail: String
    }

    var body: some View {
        let states = rowStates()
        let changed = Set(states.filter(\.value.isChanged).keys)
        let sections = index?.sections(search: search, only: changedOnly ? changed : nil) ?? []
        List {
            Toggle("import.filter.changed", isOn: $changedOnly)
                .accessibilityIdentifier("import.filter.changed")
            ForEach(sections, id: \.month) { section in
                Section {
                    ForEach(section.items) { item in
                        row(item, state: states[item.id])
                    }
                } header: {
                    if !section.month.isEmpty {
                        Text(ImportText.month(section.month))
                    }
                }
            }
        }
        .toolbarVisibility(.hidden, for: .tabBar)
        .searchable(text: $search, prompt: Text("import.search"))
        .navigationTitle(kind == .duplicates ? "import.section.duplicates" : "import.transfers.unpaired")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .bottomBar) {
                bulkButtons
            }
        }
        .task(id: model.previewRevision) {
            guard let preview = model.preview else { return }
            let kind = kind
            index = await Task.detached {
                ImportListIndex(items: kind == .duplicates ? preview.duplicateItems() : preview.unpairedItems())
            }.value
        }
    }

    @ViewBuilder private var bulkButtons: some View {
        switch kind {
        case .duplicates:
            Button("import.bulk.keepAll") { model.setAllDuplicates(.keepExisting) }
                .accessibilityIdentifier("import.bulk.keepAll")
            Spacer()
            Button("import.bulk.addAll") { model.setAllDuplicates(.addSeparate) }
                .accessibilityIdentifier("import.bulk.addAll")
        case .unpaired:
            Button("import.bulk.skipAll") { model.setAllUnpaired(.skip) }
                .accessibilityIdentifier("import.bulk.skipAll")
            Spacer()
            Button("import.bulk.importAll") { model.setAllUnpaired(.import) }
                .accessibilityIdentifier("import.bulk.importAll")
        }
    }

    private func row(_ item: ImportListItem, state: RowState?) -> some View {
        let isOn = state?.isOn ?? false
        return Button {
            toggle(item.id, isOn: isOn)
        } label: {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.title)
                    Text(item.subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    if let detail = state?.detail, !detail.isEmpty {
                        Text(detail)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    Text(Formatters.currency(item.amount, code: item.currency))
                    Text(isOn ? onLabel : offLabel)
                        .font(.caption)
                        .foregroundStyle(isOn ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
                }
            }
            .contentShape(Rectangle())
        }
        .foregroundStyle(.primary)
        .disabled(!model.canEdit)
        .swipeActions {
            Button(isOn ? offLabel : onLabel) { toggle(item.id, isOn: isOn) }
        }
        .accessibilityIdentifier(kind == .duplicates ? "import.duplicate.row" : "import.unpaired.row")
    }

    private var onLabel: LocalizedStringKey {
        kind == .duplicates ? "import.duplicate.add" : "import.unpaired.import"
    }

    private var offLabel: LocalizedStringKey {
        kind == .duplicates ? "import.duplicate.keep" : "import.unpaired.skip"
    }

    private func toggle(_ id: String, isOn: Bool) {
        switch kind {
        case .duplicates: model.setDuplicate(id, isOn ? .keepExisting : .addSeparate)
        case .unpaired: model.setUnpaired(id, isOn ? .skip : .import)
        }
    }

    private func rowStates() -> [String: RowState] {
        guard let preview = model.preview else { return [:] }
        var states: [String: RowState] = [:]
        switch kind {
        case .duplicates:
            for entry in preview.duplicates {
                let choice = model.duplicateChoice(for: entry)
                states[entry.row.sourceId] = RowState(
                    isOn: choice == .addSeparate, isChanged: model.isDuplicateChanged(entry.row.sourceId),
                    detail: entry.existing.description)
            }
        case .unpaired:
            for leg in preview.transfers.unpairedLegs {
                let choice = model.unpairedChoice(for: leg)
                states[leg.row.sourceId] = RowState(
                    isOn: choice == .import, isChanged: model.isUnpairedChanged(leg.row.sourceId), detail: ImportText.reason(leg.reason))
            }
        }
        return states
    }
}
