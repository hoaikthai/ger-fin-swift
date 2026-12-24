import SwiftUI

struct CategoryListView: View {
    @State private var model: CategoryListModel
    @State private var route: CategorySheetRoute?
    private let sheet: (CategorySheetRoute) -> CategorySheet

    init(model: CategoryListModel, sheet: @escaping (CategorySheetRoute) -> CategorySheet) {
        _model = State(initialValue: model)
        self.sheet = sheet
    }

    var body: some View {
        List {
            Section {
                Picker("categories.type", selection: $model.type) {
                    Text("categories.type.expense").tag(TransactionType.expense)
                    Text("categories.type.income").tag(TransactionType.income)
                }
                .pickerStyle(.segmented)
                .accessibilityIdentifier("categories.type")
            }
            .listRowBackground(Color.clear)
            .listRowInsets(EdgeInsets())
            if let message = model.errorMessage {
                Text(message)
                    .font(.subheadline)
                    .foregroundStyle(AppColors.expense)
            }
            if model.visible.isEmpty, model.hidden.isEmpty, model.errorMessage == nil {
                VStack(spacing: 12) {
                    Text("categories.empty")
                        .foregroundStyle(.secondary)
                    Button("categories.add") { route = .new(model.type) }
                        .buttonStyle(.borderedProminent)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 24)
            }
            if !model.visible.isEmpty {
                Section {
                    ForEach(model.visible) { row($0) }
                }
            }
            if !model.hidden.isEmpty {
                Section {
                    ForEach(model.hidden) { row($0) }
                } header: {
                    Text("categories.hiddenSection")
                        .accessibilityIdentifier("categories.hiddenSection")
                }
            }
        }
        .navigationTitle("categories.title")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    route = .new(model.type)
                } label: {
                    Image(systemName: "plus")
                }
                .accessibilityLabel(Text("categories.add"))
                .accessibilityIdentifier("categories.add")
            }
        }
        .task { model.reload() }
        .onChange(of: model.revision) { model.reload() }
        .sheet(item: $route) { sheet($0) }
    }

    private func row(_ item: CategoryRowItem) -> some View {
        Button {
            route = .edit(item.id)
        } label: {
            HStack(spacing: 12) {
                Image(systemName: item.symbol)
                    .frame(width: 24)
                    .accessibilityHidden(true)
                Text(item.name)
                    .font(.subheadline.weight(.medium))
                    .lineLimit(1)
                SyncStatusMarker(status: item.status, pendingIdentifier: "category.pending")
                    .font(.caption)
                    .labelStyle(.titleAndIcon)
                Spacer(minLength: 8)
                if item.isDefault {
                    Text("categories.default")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.leading, item.isChild ? 24 : 0)
            .foregroundStyle(item.isHidden ? Color.secondary : Color.primary)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
