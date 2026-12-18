import Foundation
import Observation

@MainActor
@Observable
final class AccountFormModel {
    private(set) var currencies: [String] = []
    private(set) var currentBalance: Double?
    private(set) var isArchived = false
    private(set) var recurringCount = 0
    private(set) var errorMessage: String?
    private(set) var closesOnError = false
    var name = ""
    var descriptionText = ""

    private var storedCurrency = DashboardViewModel.fallbackCurrency
    private var storedStartingBalanceText = ""
    private var original: AccountDTO?
    private var loadedStartingBalance: Double = 0
    private var transactionCount = 0

    @ObservationIgnored private let reader: LocalReader
    @ObservationIgnored private let repository: AccountRepository
    @ObservationIgnored private let editingId: String?

    init(route: AccountSheetRoute, reader: LocalReader, repository: AccountRepository) {
        self.reader = reader
        self.repository = repository
        switch route {
        case .new: editingId = nil
        case .edit(let id): editingId = id
        }
    }

    var currency: String {
        get { storedCurrency }
        set {
            storedCurrency = newValue
            startingBalanceText = storedStartingBalanceText
        }
    }

    var startingBalanceText: String {
        get { storedStartingBalanceText }
        set { storedStartingBalanceText = AmountInput.sanitize(newValue, wholeOnly: isWholeOnly) }
    }

    var isEditing: Bool { editingId != nil }

    var isCurrencyLocked: Bool { isEditing && transactionCount > 0 }

    var isStartingBalanceEditable: Bool { !isEditing || original?.initialBalance != nil }

    var canDelete: Bool { original != nil && transactionCount == 0 && recurringCount == 0 }

    var nameError: String? {
        trimmedName.isEmpty ? String(localized: "accounts.error.nameRequired") : nil
    }

    var canSave: Bool {
        guard nameError == nil else { return false }
        guard isEditing else { return true }
        guard let original else { return false }
        return edit(from: original) != nil
    }

    func load() {
        do {
            let accounts = try reader.all(AccountDTO.self)
            let baseCurrency = try reader.settings()?.baseCurrency ?? DashboardViewModel.fallbackCurrency
            var codes = Set(try reader.rates().keys).union([DashboardViewModel.fallbackCurrency, baseCurrency])
            if let editingId {
                guard let account = accounts.first(where: { $0.id == editingId }) else {
                    errorMessage = String(localized: "accounts.error.notFound")
                    closesOnError = true
                    return
                }
                original = account
                codes.insert(account.currency)
                name = account.name
                descriptionText = account.description ?? ""
                isArchived = !account.isActive
                storedCurrency = account.currency
                storedStartingBalanceText = account.initialBalance.map { AmountInput.format($0, wholeOnly: isWholeOnly) } ?? ""
                loadedStartingBalance = startingBalance
                transactionCount = try reader.transactionCount(accountId: editingId)
                recurringCount = try reader.recurringCount(accountId: editingId)
                currentBalance = AccountBalances.current(accounts, pending: try reader.pendingEffects())[editingId]
            } else {
                currency = baseCurrency
            }
            currencies = codes.sorted()
            errorMessage = nil
        } catch {
            errorMessage = Self.message(for: error)
        }
    }

    func save() -> Bool {
        guard canSave else { return false }
        return perform {
            if let editingId {
                guard let original, let edit = edit(from: original) else { return }
                try repository.update(editingId, edit)
            } else {
                try repository.create(name: trimmedName, currency: currency, initialBalance: startingBalance,
                                      description: trimmedDescription.isEmpty ? nil : trimmedDescription)
            }
        }
    }

    func archive() -> Bool {
        setActive(false)
    }

    func restore() -> Bool {
        setActive(true)
    }

    func delete() -> Bool {
        guard canDelete, let editingId else { return false }
        return perform { try repository.delete(editingId) }
    }

    static func message(for error: any Error) -> String {
        switch error as? AccountRepository.RepositoryError {
        case .notFound: String(localized: "accounts.error.notFound")
        case .startingBalanceUnknown, nil: String(localized: "errors.unexpected")
        }
    }

    private var isWholeOnly: Bool { AmountInput.isWholeOnly(currency: currency) }

    private var trimmedName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    private var trimmedDescription: String { descriptionText.trimmingCharacters(in: .whitespacesAndNewlines) }

    private var startingBalance: Double { AmountInput.parse(startingBalanceText, wholeOnly: isWholeOnly) ?? 0 }

    private func setActive(_ isActive: Bool) -> Bool {
        guard let editingId else { return false }
        return perform {
            try repository.update(editingId, AccountRepository.Edit(isActive: isActive))
            isArchived = !isActive
        }
    }

    private func perform(_ action: () throws -> Void) -> Bool {
        do {
            try action()
            errorMessage = nil
            return true
        } catch {
            errorMessage = Self.message(for: error)
            return false
        }
    }

    private func edit(from original: AccountDTO) -> AccountRepository.Edit? {
        var edit = AccountRepository.Edit()
        if trimmedName != original.name { edit.name = trimmedName }
        if !isCurrencyLocked, currency != original.currency { edit.currency = currency }
        if isStartingBalanceEditable, startingBalance != loadedStartingBalance { edit.initialBalance = startingBalance }
        if trimmedDescription != (original.description ?? "") { edit.description = trimmedDescription }
        let isEmpty = edit.name == nil && edit.currency == nil && edit.initialBalance == nil && edit.description == nil
        return isEmpty ? nil : edit
    }
}
