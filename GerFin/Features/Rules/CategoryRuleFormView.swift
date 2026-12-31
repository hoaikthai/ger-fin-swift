import SwiftUI

struct CategoryRuleFormView: View {
    @State private var model: CategoryRuleFormModel
    @State private var picksCategory = false
    @Environment(\.dismiss) private var dismiss

    init(model: CategoryRuleFormModel) {
        _model = State(initialValue: model)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("rules.keyword", text: $model.keyword)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .accessibilityIdentifier("rule.keyword")
                } header: {
                    Text("rules.keyword")
                } footer: {
                    Text("rules.keyword.hint")
                }
                Section {
                    Button {
                        picksCategory = true
                    } label: {
                        categoryRow
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("rule.category")
                } header: {
                    Text("rules.category")
                } footer: {
                    if let typeName = model.selectedTypeName {
                        Text("rules.category.footer \(typeName)")
                    }
                }
            }
            .navigationTitle(model.isEditing ? "rules.editTitle" : "rules.newTitle")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("transactions.cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("transactions.save") { if model.save() { dismiss() } }
                        .disabled(!model.canSave)
                        .accessibilityIdentifier("rule.save")
                }
            }
            .alert(
                Text(model.errorMessage ?? ""),
                isPresented: Binding(
                    get: { model.errorMessage != nil },
                    set: { if !$0 { model.dismissError() } }
                )
            ) {
                Button("common.dismiss", role: .cancel) {}
            }
        }
        .sheet(isPresented: $picksCategory) {
            CategoryPickerSheet(groups: model.categoryGroups, selection: $model.categoryId)
        }
    }

    private var categoryRow: some View {
        HStack(spacing: 12) {
            if let category = model.selectedCategory {
                Text(EmojiIcon.category(category))
                    .accessibilityHidden(true)
                Text(category.name)
                Spacer(minLength: 8)
                Text(category.type == TransactionType.income.rawValue ? "categories.type.income" : "categories.type.expense")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                Text("rules.category.choose")
                    .foregroundStyle(.secondary)
                Spacer(minLength: 8)
            }
            Image(systemName: "chevron.right")
                .font(.caption)
                .foregroundStyle(.tertiary)
                .accessibilityHidden(true)
        }
        .contentShape(Rectangle())
    }
}
