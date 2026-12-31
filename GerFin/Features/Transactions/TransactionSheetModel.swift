import Foundation
import Observation

@MainActor
@Observable
final class TransactionSheetModel {
    let route: TransactionSheetRoute
    let form: TransactionFormModel
    let transfer: TransferFormModel
    private(set) var transferDetail: TransferDetail?
    private(set) var alertMessage: String?
    private(set) var isAlertShown = false
    private(set) var closesOnAlert = false

    private var storedMode: TransactionSheetMode

    @ObservationIgnored private let reader: LocalReader
    @ObservationIgnored private let repository: TransactionRepository
    @ObservationIgnored private var hasLoaded = false
    @ObservationIgnored private var hasLoadedTransfer = false

    init(
        route: TransactionSheetRoute, reader: LocalReader, repository: TransactionRepository,
        recurring: RecurringRepository? = nil, now: @escaping () -> Date = Date.init, calendar: Calendar = .current
    ) {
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
        storedMode = initialMode
        form = TransactionFormModel(
            reader: reader, repository: repository, recurring: recurring,
            editingId: editingId,
            type: initialMode.transactionType ?? .expense, now: now, calendar: calendar)
        transfer = TransferFormModel(reader: reader, repository: repository, now: now, calendar: calendar)
    }

    var mode: TransactionSheetMode {
        get { storedMode }
        set {
            storedMode = newValue
            if let type = newValue.transactionType { form.type = type }
            if newValue == .transfer { loadTransfer() }
        }
    }

    var isEditing: Bool {
        if case .edit = route { true } else { false }
    }

    var modes: [TransactionSheetMode] {
        guard isEditing else { return TransactionSheetMode.allCases }
        guard form.isDebtLinked else { return [.expense, .income] }
        return [form.type == .income ? .income : .expense]
    }

    var showsModePicker: Bool {
        transferDetail == nil && (form.isAvailable || !isEditing)
    }

    var showsSave: Bool {
        guard transferDetail == nil else { return false }
        return mode == .transfer ? transfer.isAvailable : form.isAvailable
    }

    var canSave: Bool {
        mode == .transfer ? transfer.canSave : form.canSave
    }

    var initialAmountTarget: AmountTarget? { isEditing ? nil : .amount }

    func isWholeOnly(for target: AmountTarget) -> Bool? {
        guard transferDetail == nil else { return nil }
        switch target {
        case .amount:
            if mode == .transfer {
                return transfer.isAvailable ? AmountInput.isWholeOnly(currency: transfer.fromCurrency) : nil
            }
            return form.isAvailable ? AmountInput.isWholeOnly(currency: form.currency) : nil
        case .received:
            guard mode == .transfer, transfer.isAvailable, transfer.needsReceivedAmount else { return nil }
            return AmountInput.isWholeOnly(currency: transfer.toCurrency)
        case .fee:
            guard mode == .transfer, transfer.isAvailable, transfer.hasFee else { return nil }
            return AmountInput.isWholeOnly(currency: transfer.fromCurrency)
        }
    }

    func apply(_ key: NumberPadKey, to target: AmountTarget) {
        guard let wholeOnly = isWholeOnly(for: target) else { return }
        switch target {
        case .amount where mode == .transfer:
            transfer.amountText = AmountInput.applying(key, to: transfer.amountText, wholeOnly: wholeOnly)
        case .amount:
            form.amountText = AmountInput.applying(key, to: form.amountText, wholeOnly: wholeOnly)
        case .received:
            transfer.receivedText = AmountInput.applying(key, to: transfer.receivedText, wholeOnly: wholeOnly)
        case .fee:
            transfer.feeText = AmountInput.applying(key, to: transfer.feeText, wholeOnly: wholeOnly)
        }
    }

    func load() {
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

    func save() -> Bool {
        let saved = mode == .transfer ? transfer.save() : form.save()
        if !saved { showWriteError(mode == .transfer ? transfer.errorMessage : form.errorMessage) }
        return saved
    }

    func deleteTransaction() -> Bool {
        let deleted = form.delete()
        if !deleted { showWriteError(form.errorMessage) }
        return deleted
    }

    func deleteTransfer() -> Bool {
        guard let transferDetail else { return false }
        do {
            try repository.delete(transferDetail.sourceId)
            return true
        } catch {
            showWriteError(TransactionFormModel.message(for: error))
            return false
        }
    }

    func dismissAlert() -> Bool {
        isAlertShown = false
        return closesOnAlert
    }

    private func loadTransfer() {
        guard !hasLoadedTransfer else { return }
        hasLoadedTransfer = true
        transfer.load()
        show(transfer.errorMessage)
    }

    private func showWriteError(_ message: String?) {
        guard let message else { return }
        show(message)
        guard case .edit(let id) = route else { return }
        do {
            closesOnAlert = try reader.transaction(id: id) == nil
        } catch {
            closesOnAlert = true
        }
    }

    private func show(_ message: String?) {
        guard let message else { return }
        alertMessage = message
        isAlertShown = true
    }

    private func showAndClose(_ message: String) {
        show(message)
        closesOnAlert = true
    }
}
