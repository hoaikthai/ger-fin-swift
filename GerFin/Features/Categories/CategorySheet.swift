import SwiftUI

struct CategorySheet: View {
    @State private var model: CategoryFormModel
    @State private var isNameEdited = false
    @State private var confirmsDelete = false
    @Environment(\.dismiss) private var dismiss

    init(route: CategorySheetRoute, reader: LocalReader, categories: CategoryRepository, settings: SettingsRepository) {
        _model = State(
            initialValue: CategoryFormModel(
                route: route, reader: reader,
                categories: categories, settings: settings))
    }

    private var name: Binding<String> {
        Binding(
            get: { model.name },
            set: {
                model.name = $0
                isNameEdited = true
            })
    }

    var body: some View {
        NavigationStack {
            Form {
                if model.isDefault {
                    Section {
                        Text(model.name)
                    }
                } else {
                    ownFields
                }
                Section {
                    Toggle("categories.active", isOn: $model.isActive)
                        .disabled(!model.isActiveAvailable)
                        .accessibilityIdentifier("category.active")
                } footer: {
                    if !model.isActiveAvailable { Text("categories.activeUnavailable") }
                }
                if model.canDelete {
                    Section {
                        Button("categories.delete", role: .destructive) { confirmsDelete = true }
                            .accessibilityIdentifier("category.delete")
                            .confirmationDialog(
                                "categories.deleteTitle", isPresented: $confirmsDelete,
                                titleVisibility: .visible
                            ) {
                                Button("categories.deleteConfirm", role: .destructive) { close(if: model.delete()) }
                            } message: {
                                Text("categories.deleteMessage")
                            }
                    }
                } else if model.showsInUseNote {
                    Section {
                        Text("categories.inUse")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .navigationTitle(model.isEditing ? "categories.editTitle" : "categories.newTitle")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("transactions.cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("transactions.save") { close(if: model.save()) }
                        .disabled(!model.canSave)
                        .accessibilityIdentifier("category.save")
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
        .onAppear { model.load() }
    }

    @ViewBuilder
    private var ownFields: some View {
        Section {
            TextField("categories.name", text: name)
                .accessibilityIdentifier("category.name")
        } footer: {
            if isNameEdited, let nameError = model.nameError {
                Text(nameError)
                    .foregroundStyle(AppColors.expense)
            }
        }
        Section {
            Picker("categories.type", selection: $model.type) {
                Text("categories.type.expense").tag(TransactionType.expense)
                Text("categories.type.income").tag(TransactionType.income)
            }
            .disabled(model.isTypeLocked)
            .accessibilityIdentifier("category.type")
        } footer: {
            if model.isTypeLocked { Text("categories.typeLocked") }
        }
        Section {
            Picker("categories.parent", selection: $model.parentId) {
                Text("categories.parent.none").tag(String?.none)
                ForEach(model.parentOptions) { Text($0.name).tag(String?.some($0.id)) }
            }
            .disabled(model.isParentLocked)
            .accessibilityIdentifier("category.parent")
        } footer: {
            if model.isParentLocked && !model.isTypeLocked { Text("categories.parentLocked") }
        }
    }

    private func close(if closes: Bool) {
        if closes { dismiss() }
    }
}
