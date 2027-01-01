import SwiftUI

struct AccountListView: View {
    @State private var model: AccountListModel
    @State private var route: AccountSheetRoute?
    @State private var showsArchived = false
    private let sheet: (AccountSheetRoute) -> AccountSheet

    init(model: AccountListModel, sheet: @escaping (AccountSheetRoute) -> AccountSheet) {
        _model = State(initialValue: model)
        self.sheet = sheet
    }

    var body: some View {
        List {
            if let message = model.errorMessage {
                Text(message)
                    .font(.subheadline)
                    .foregroundStyle(AppColors.expense)
            }
            if model.isEmpty, model.errorMessage == nil {
                VStack(spacing: 12) {
                    Text("accounts.empty")
                        .foregroundStyle(.secondary)
                    Button("accounts.add") { route = .new }
                        .buttonStyle(.borderedProminent)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 24)
            }
            if !model.active.isEmpty {
                Section {
                    ForEach(model.active) { row($0) }
                }
            }
            if !model.archived.isEmpty {
                Section {
                    DisclosureGroup(isExpanded: $showsArchived) {
                        ForEach(model.archived) { row($0) }
                    } label: {
                        Text("accounts.archivedSection \(model.archived.count)")
                    }
                    .accessibilityIdentifier("accounts.archivedSection")
                }
            }
        }
        .navigationTitle("accounts.title")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    route = .new
                } label: {
                    Image(systemName: "plus")
                }
                .accessibilityLabel(Text("accounts.add"))
                .accessibilityIdentifier("accounts.add")
            }
        }
        .onAppear { model.appear() }
        .onDisappear { model.disappear() }
        .onChange(of: model.revision) { model.revisionChanged() }
        .sheet(item: $route) { sheet($0) }
    }

    private func row(_ item: AccountRowItem) -> some View {
        Button {
            route = .edit(item.id)
        } label: {
            HStack(spacing: 12) {
                Text(item.icon)
                    .frame(width: 36, height: 36)
                    .background(.secondary.opacity(0.15), in: RoundedRectangle(cornerRadius: 8))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.name)
                        .font(.subheadline.weight(.medium))
                        .lineLimit(1)
                    HStack(spacing: 6) {
                        Text(item.currency)
                        SyncStatusMarker(status: item.status, pendingIdentifier: "account.pending")
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .labelStyle(.titleAndIcon)
                }
                Spacer(minLength: 8)
                Text(Formatters.currency(item.balance, code: item.currency))
                    .font(.subheadline.bold())
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
