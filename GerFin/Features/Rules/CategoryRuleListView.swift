import SwiftUI

struct CategoryRuleListView: View {
    @State private var model: CategoryRuleListModel
    @State private var route: CategoryRuleSheetRoute?
    @State private var fallbackPicker: FallbackPicker?
    private let form: (CategoryRuleDTO?) -> CategoryRuleFormView

    init(model: CategoryRuleListModel, form: @escaping (CategoryRuleDTO?) -> CategoryRuleFormView) {
        _model = State(initialValue: model)
        self.form = form
    }

    var body: some View {
        List {
            if let message = model.errorMessage {
                ErrorBanner(message: message, onDismiss: { model.dismissError() })
            }
            Section {
                Text("rules.intro")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            .listRowBackground(Color.clear)
            .listRowInsets(EdgeInsets())
            if model.rows.isEmpty {
                VStack(spacing: 12) {
                    Text("rules.empty")
                        .foregroundStyle(.secondary)
                    Button("rules.add") { route = .new }
                        .buttonStyle(.borderedProminent)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 24)
            } else {
                Section {
                    ForEach(model.rows) { row($0) }
                } header: {
                    Text("rules.section")
                } footer: {
                    Text("rules.swipeHint")
                }
            }
            Section("rules.fallback.section") {
                fallbackRow("rules.fallback.expense", category: model.expenseFallback, type: .expense)
                fallbackRow("rules.fallback.income", category: model.incomeFallback, type: .income)
            }
        }
        .navigationTitle("rules.title")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    route = .new
                } label: {
                    Image(systemName: "plus")
                }
                .accessibilityLabel(Text("rules.add"))
                .accessibilityIdentifier("rules.add")
            }
        }
        .task { model.load() }
        .onChange(of: model.revision) { model.load() }
        .sheet(item: $route) { form($0.rule) }
        .sheet(item: $fallbackPicker) { picker in
            CategoryPickerSheet(
                groups: model.fallbackGroups(for: picker.type), selection: fallbackSelection(picker.type))
        }
    }

    private func row(_ item: CategoryRuleListModel.Row) -> some View {
        Button {
            if let rule = model.rule(item.id) { route = .edit(rule) }
        } label: {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.keyword)
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(1)
                    meta(item)
                        .font(.caption)
                        .foregroundStyle(item.isBroken ? Color.orange : Color.secondary)
                }
                Spacer(minLength: 8)
                HStack(spacing: 6) {
                    if item.isBroken {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .accessibilityHidden(true)
                    } else if let icon = item.categoryIcon {
                        Text(icon)
                            .accessibilityHidden(true)
                    }
                    Text(item.categoryName)
                        .lineLimit(1)
                }
                .font(.subheadline)
                .foregroundStyle(item.isBroken ? Color.orange : Color.primary)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .swipeActions {
            Button(role: .destructive) {
                model.delete(item.id)
            } label: {
                Image(systemName: "trash")
                    .accessibilityLabel(Text("common.delete"))
            }
        }
        .accessibilityIdentifier("rule.row")
    }

    @ViewBuilder
    private func meta(_ item: CategoryRuleListModel.Row) -> some View {
        if item.isBroken {
            Text("rules.broken")
        } else if item.categoryType == .income {
            Text("categories.type.income")
        } else {
            Text("categories.type.expense")
        }
    }

    private func fallbackRow(_ title: LocalizedStringKey, category: CategoryDTO?, type: TransactionType) -> some View {
        Button {
            fallbackPicker = FallbackPicker(type: type)
        } label: {
            HStack(spacing: 12) {
                Text(title)
                Spacer(minLength: 8)
                if let category {
                    Text(EmojiIcon.category(category))
                        .accessibilityHidden(true)
                    Text(category.name)
                        .foregroundStyle(.secondary)
                } else {
                    Text("rules.fallback.notSet")
                        .foregroundStyle(.secondary)
                }
                Image(systemName: "chevron.right")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
                    .accessibilityHidden(true)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .swipeActions {
            if category != nil {
                Button("rules.fallback.clear", role: .destructive) { model.setFallback(nil, for: type) }
            }
        }
        .accessibilityIdentifier("rules.fallback.\(type.rawValue)")
    }

    private func fallbackSelection(_ type: TransactionType) -> Binding<String?> {
        Binding(
            get: { type == .expense ? model.expenseFallback?.id : model.incomeFallback?.id },
            set: { model.setFallback($0, for: type) })
    }
}
