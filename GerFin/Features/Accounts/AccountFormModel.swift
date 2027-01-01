import Foundation
import Observation

@MainActor
@Observable
final class AccountFormModel {
    private(set) var currencies: [String] = []
    private(set) var currentBalance: Decimal?
    private(set) var isArchived = false
    private(set) var recurringCount = 0
    private(set) var errorMessage: String?
    private(set) var closesOnError = false
    var name = ""
    var descriptionText = ""

    private var storedCurrency = DashboardViewModel.fallbackCurrency
    private var storedStartingBalanceText = ""
    private var original: AccountDTO?
    private var pickedIcon: String?
    private var loadedStartingBalance: Decimal = 0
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
            guard !isCurrencyLocked else { return }
            storedCurrency = newValue
            startingBalanceText = storedStartingBalanceText
        }
    }

    var startingBalanceText: String {
        get { storedStartingBalanceText }
        set { storedStartingBalanceText = AmountInput.sanitize(newValue, wholeOnly: isWholeOnly) }
    }

    func apply(_ key: NumberPadKey) {
        startingBalanceText = AmountInput.applying(key, to: startingBalanceText, wholeOnly: isWholeOnly)
    }

    var icon: String {
        if let pickedIcon { return pickedIcon }
        return original.map(EmojiIcon.account) ?? EmojiIcon.accountFallback
    }

    var isEditing: Bool { editingId != nil }

    var isCurrencyLocked: Bool { isEditing && (original == nil || transactionCount > 0) }

    var isStartingBalanceEditable: Bool { !isEditing || original?.initialBalance != nil }

    var canDelete: Bool { original != nil && transactionCount == 0 && recurringCount == 0 }

    var nameError: String? {
        if trimmedName.isEmpty { return String(localized: "accounts.error.nameRequired") }
        return Validators.nameLengthError(trimmedName)
    }

    var descriptionError: String? { Validators.descriptionLengthError(trimmedDescription) }

    var canSave: Bool {
        guard nameError == nil, descriptionError == nil, AmountInput.error(for: startingBalanceText, wholeOnly: isWholeOnly) == nil else {
            return false
        }
        guard isEditing else { return true }
        guard let original else { return false }
        return edit(from: original) != nil
    }

    func load() {
        do {
            let accounts = try reader.all(AccountDTO.self)
            let baseCurrency = try reader.settings()?.baseCurrency ?? DashboardViewModel.fallbackCurrency
            var codes = Set(CurrencyChoices.codes(rates: try reader.rates(), baseCurrency: baseCurrency))
            if let editingId {
                guard let account = accounts.first(where: { $0.id == editingId }) else {
                    errorMessage = String(localized: "accounts.error.notFound")
                    closesOnError = true
                    return
                }
                let transactions = try reader.transactionCount(accountId: editingId)
                let recurring = try reader.recurringCount(accountId: editingId)
                let balance = AccountBalances.current(accounts, pending: try reader.pendingEffects())[editingId]
                codes.insert(account.currency)
                name = account.name
                descriptionText = account.description ?? ""
                isArchived = !account.isActive
                storedCurrency = account.currency
                storedStartingBalanceText = account.initialBalance.map { AmountInput.format($0, wholeOnly: isWholeOnly) } ?? ""
                loadedStartingBalance = startingBalance
                transactionCount = transactions
                recurringCount = recurring
                currentBalance = balance
                original = account
            } else {
                currency = baseCurrency
            }
            currencies = codes.sorted()
            errorMessage = nil
        } catch {
            errorMessage = Self.message(for: error)
        }
    }

    func pickIcon(_ icon: String) {
        guard let value = EmojiRule.normalized(icon) else { return }
        pickedIcon = value
    }

    func save() -> Bool {
        guard canSave else { return false }
        return perform {
            if let editingId {
                guard let original, let edit = edit(from: original) else { return }
                try repository.update(editingId, edit)
            } else {
                try repository.create(
                    name: trimmedName, currency: currency, initialBalance: startingBalance,
                    description: trimmedDescription.isEmpty ? nil : trimmedDescription,
                    icon: icon)
            }
        }
    }

    func archive() -> Bool {
        guard !isArchived else { return false }
        return setActive(false)
    }

    func restore() -> Bool {
        guard isArchived else { return false }
        return setActive(true)
    }

    func delete() -> Bool {
        guard canDelete, let editingId else { return false }
        return perform { try repository.delete(editingId) }
    }

    func dismissError() -> Bool {
        errorMessage = nil
        return closesOnError
    }

    static func message(for error: any Error) -> String {
        switch error as? AccountRepository.RepositoryError {
        case .notFound: String(localized: "accounts.error.notFound")
        case .startingBalanceUnknown, nil: String(localized: "errors.unexpected")
        }
    }

    var isWholeOnly: Bool { AmountInput.isWholeOnly(currency: currency) }

    private var trimmedName: String { Self.trimmed(name) }

    private var trimmedDescription: String { Self.trimmed(descriptionText) }

    private static func trimmed(_ text: String) -> String { text.trimmingCharacters(in: .whitespacesAndNewlines) }

    private var startingBalance: Decimal { AmountInput.parse(startingBalanceText, wholeOnly: isWholeOnly) ?? 0 }

    private func setActive(_ isActive: Bool) -> Bool {
        guard original != nil, let editingId else { return false }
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
        if trimmedName != Self.trimmed(original.name) { edit.name = trimmedName }
        if !isCurrencyLocked, currency != original.currency { edit.currency = currency }
        if isStartingBalanceEditable, startingBalance != loadedStartingBalance { edit.initialBalance = startingBalance }
        if trimmedDescription != Self.trimmed(original.description ?? "") { edit.description = trimmedDescription }
        if let pickedIcon, pickedIcon != EmojiIcon.account(original) { edit.icon = pickedIcon }
        let isEmpty =
            edit.name == nil && edit.currency == nil && edit.initialBalance == nil && edit.description == nil
            && edit.icon == nil
        return isEmpty ? nil : edit
    }
}
