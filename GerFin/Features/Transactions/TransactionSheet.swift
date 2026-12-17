import SwiftUI

struct TransactionSheet: View {
    let route: TransactionSheetRoute
    private let reader: LocalReader
    private let repository: TransactionRepository
    @State private var mode: TransactionSheetMode
    @State private var form: TransactionFormModel
    @State private var transfer: TransferFormModel
    @State private var transferDetail: TransferDetail?
    @State private var hasLoaded = false
    @State private var hasLoadedTransfer = false
    @State private var shownError: String?
    @State private var closesOnAlert = false
    @Environment(\.dismiss) private var dismiss

    init(route: TransactionSheetRoute, reader: LocalReader, repository: TransactionRepository) {
        self.route = route
        self.reader = reader
        self.repository = repository
        let initialMode: TransactionSheetMode
        let editingId: String?
        switch route {
        case .new(let mode):
            initialMode = mode
            editingId = nil
        case .edit(let id):
            initialMode = .expense
            editingId = id
        }
        _mode = State(initialValue: initialMode)
        _form = State(initialValue: TransactionFormModel(reader: reader, repository: repository, editingId: editingId,
                                                         type: initialMode.transactionType ?? .expense))
        _transfer = State(initialValue: TransferFormModel(reader: reader, repository: repository))
    }

    private var isEditing: Bool {
        if case .edit = route { true } else { false }
    }

    private var modes: [TransactionSheetMode] {
        isEditing ? [.expense, .income] : TransactionSheetMode.allCases
    }

    private var showsSave: Bool {
        guard transferDetail == nil else { return false }
        return mode == .transfer ? transfer.isAvailable : form.isAvailable
    }

    private var deleteAction: (() -> Void)? {
        guard isEditing else { return nil }
        return { deleteTransaction() }
    }

    private var canSave: Bool {
        mode == .transfer ? transfer.canSave : form.canSave
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    if let transferDetail {
                        TransferDetailView(detail: transferDetail) { deleteTransfer(transferDetail.sourceId) }
                    } else {
                        if form.isAvailable || !isEditing {
                            Picker(selection: $mode) {
                                ForEach(modes, id: \.self) { mode in
                                    Text(mode.title).tag(mode)
                                }
                            } label: {
                                Text("transactions.mode")
                            }
                            .pickerStyle(.segmented)
                            .labelsHidden()
                        }
                        if mode == .transfer {
                            TransferFormView(model: transfer)
                        } else {
                            TransactionFormView(model: form, onDelete: deleteAction)
                        }
                    }
                }
                .padding(16)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(AppColors.background)
            .navigationTitle(isEditing ? "transactions.edit" : "transactions.new")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("transactions.cancel") { dismiss() }
                }
                if showsSave {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("transactions.save", action: save)
                            .disabled(!canSave)
                            .accessibilityIdentifier("transaction.save")
                    }
                }
            }
            .alert(Text(shownError ?? ""), isPresented: Binding(
                get: { shownError != nil },
                set: { if !$0 { closeError() } }
            )) {
                Button("common.dismiss", role: .cancel) {}
            }
        }
        .onAppear(perform: load)
        .onChange(of: mode) { _, newMode in
            if let type = newMode.transactionType { form.type = type }
            if newMode == .transfer { loadTransfer() }
        }
    }

    private func load() {
        guard !hasLoaded else { return }
        hasLoaded = true
        guard case .edit(let id) = route else {
            form.load()
            show(form.errorMessage)
            if mode == .transfer { loadTransfer() }
            return
        }
        do {
            if try reader.transaction(id: id)?.relatedTransactionId != nil {
                transferDetail = try TransferDetail.load(id: id, reader: reader)
                if transferDetail == nil { showAndClose(String(localized: "transactions.error.notFound")) }
                return
            }
        } catch {
            showAndClose(TransactionFormModel.message(for: error))
            return
        }
        form.load()
        if let message = form.errorMessage {
            showAndClose(message)
            return
        }
        if form.type == .income { mode = .income }
    }

    private func loadTransfer() {
        guard !hasLoadedTransfer else { return }
        hasLoadedTransfer = true
        transfer.load()
        show(transfer.errorMessage)
    }

    private func save() {
        let saved = mode == .transfer ? transfer.save() : form.save()
        if saved {
            dismiss()
        } else {
            showWriteError(mode == .transfer ? transfer.errorMessage : form.errorMessage)
        }
    }

    private func deleteTransaction() {
        if form.delete() {
            dismiss()
        } else {
            showWriteError(form.errorMessage)
        }
    }

    private func deleteTransfer(_ sourceId: String) {
        do {
            try repository.delete(sourceId)
            dismiss()
        } catch {
            showWriteError(TransactionFormModel.message(for: error))
        }
    }

    private func showWriteError(_ message: String?) {
        guard let message else { return }
        shownError = message
        guard case .edit(let id) = route else { return }
        do {
            closesOnAlert = try reader.transaction(id: id) == nil
        } catch {
            closesOnAlert = true
        }
    }

    private func show(_ message: String?) {
        if let message { shownError = message }
    }

    private func showAndClose(_ message: String) {
        shownError = message
        closesOnAlert = true
    }

    private func closeError() {
        shownError = nil
        if closesOnAlert { dismiss() }
    }
}
