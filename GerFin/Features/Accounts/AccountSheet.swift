import SwiftUI

struct AccountSheet: View {
    @State private var model: AccountFormModel
    @State private var isNameEdited = false
    @State private var confirmsArchive = false
    @State private var confirmsDelete = false
    @State private var showsPad = false
    @State private var picksIcon = false
    @FocusState private var focusedField: Field?
    @Environment(\.dismiss) private var dismiss

    private enum Field {
        case name
        case description
    }

    init(route: AccountSheetRoute, reader: LocalReader, repository: AccountRepository) {
        _model = State(initialValue: AccountFormModel(route: route, reader: reader, repository: repository))
    }

    private var name: Binding<String> {
        Binding(
            get: { model.name },
            set: {
                model.name = $0
                isNameEdited = true
            })
    }

    private var archiveMessage: String {
        var lines = [String(localized: "accounts.archiveMessage")]
        if model.recurringCount > 0 { lines.append(String(localized: "accounts.archiveRecurring \(model.recurringCount)")) }
        return lines.joined(separator: "\n")
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    iconRow
                    TextField("accounts.name", text: name)
                        .focused($focusedField, equals: .name)
                        .accessibilityIdentifier("account.name")
                } footer: {
                    if isNameEdited, let nameError = model.nameError {
                        Text(nameError)
                            .foregroundStyle(AppColors.expense)
                    }
                }
                Section {
                    Picker("accounts.currency", selection: $model.currency) {
                        ForEach(model.currencies, id: \.self) { Text($0).tag($0) }
                    }
                    .disabled(model.isCurrencyLocked)
                } footer: {
                    if model.isCurrencyLocked { Text("accounts.currencyLocked") }
                }
                Section {
                    AmountDisplay(
                        text: model.startingBalanceText, currency: model.currency, isActive: showsPad,
                        identifier: "account.startingBalance", label: "accounts.startingBalance"
                    ) {
                        focusedField = nil
                        showsPad = true
                    }
                    .disabled(!model.isStartingBalanceEditable)
                    if let currentBalance = model.currentBalance {
                        LabeledContent(
                            "accounts.currentBalance",
                            value: Formatters.currency(currentBalance, code: model.currency))
                    }
                } header: {
                    Text("accounts.startingBalance")
                } footer: {
                    if !model.isStartingBalanceEditable { Text("accounts.startingBalanceUnknown") }
                }
                Section {
                    TextField("accounts.description", text: $model.descriptionText, axis: .vertical)
                        .focused($focusedField, equals: .description)
                        .accessibilityIdentifier("account.description")
                } footer: {
                    if let descriptionError = model.descriptionError {
                        Text(descriptionError)
                            .foregroundStyle(AppColors.expense)
                    }
                }
                if model.isEditing {
                    actions
                }
            }
            .safeAreaInset(edge: .bottom) {
                if showsPad, model.isStartingBalanceEditable {
                    NumberPad(wholeOnly: model.isWholeOnly) { model.apply($0) }
                }
            }
            .onChange(of: focusedField) { _, field in
                if field != nil { showsPad = false }
            }
            .navigationTitle(model.isEditing ? "accounts.editTitle" : "accounts.newTitle")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("transactions.cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("transactions.save") { close(if: model.save()) }
                        .disabled(!model.canSave)
                        .accessibilityIdentifier("account.save")
                }
            }
            .alert(
                Text(model.errorMessage ?? ""),
                isPresented: Binding(
                    get: { model.errorMessage != nil },
                    set: { if !$0 { close(if: model.dismissError()) } }
                )
            ) {
                Button("common.dismiss", role: .cancel) {}
            }
        }
        .onAppear { model.load() }
        .sheet(isPresented: $picksIcon) {
            EmojiPicker(current: model.icon) { model.pickIcon($0) }
        }
    }

    private var iconRow: some View {
        Button {
            picksIcon = true
        } label: {
            LabeledContent("accounts.icon") {
                Text(model.icon)
                    .font(.largeTitle)
            }
        }
        .accessibilityIdentifier("account.icon")
    }

    private var actions: some View {
        Section {
            if model.isArchived {
                Button("accounts.restore") { close(if: model.restore()) }
                    .accessibilityIdentifier("account.restore")
            } else {
                Button("accounts.archive") { confirmsArchive = true }
                    .accessibilityIdentifier("account.archive")
                    .confirmationDialog(
                        "accounts.archiveTitle", isPresented: $confirmsArchive,
                        titleVisibility: .visible
                    ) {
                        Button("accounts.archiveConfirm", role: .destructive) { close(if: model.archive()) }
                    } message: {
                        Text(archiveMessage)
                    }
            }
            if model.canDelete {
                Button("accounts.delete", role: .destructive) { confirmsDelete = true }
                    .accessibilityIdentifier("account.delete")
                    .confirmationDialog(
                        "accounts.deleteTitle", isPresented: $confirmsDelete,
                        titleVisibility: .visible
                    ) {
                        Button("accounts.deleteConfirm", role: .destructive) { close(if: model.delete()) }
                    } message: {
                        Text("accounts.deleteMessage")
                    }
            }
        }
    }

    private func close(if closes: Bool) {
        if closes { dismiss() }
    }
}
