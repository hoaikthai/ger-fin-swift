import Foundation
import Observation

@MainActor
@Observable
final class TransactionFormModel {
    static let usageWindowDays = 90

    private(set) var categories: [CategoryOption] = []
    private(set) var accounts: [AccountDTO] = []
    private(set) var isAvailable = false
    private(set) var errorMessage: String?
    var categoryId: String?
    var description = ""
    var date: Date

    private var storedType: TransactionType
    private var storedAmountText = ""
    private var storedAccountId: String?
    private var original: TransactionDTO?
    private var loadedAmount: Double?

    @ObservationIgnored private let reader: LocalReader
    @ObservationIgnored private let repository: TransactionRepository
    @ObservationIgnored private let editingId: String?
    @ObservationIgnored private let now: () -> Date
    @ObservationIgnored private let calendar: Calendar
    @ObservationIgnored private var allCategories: [CategoryDTO] = []
    @ObservationIgnored private var usage: [String: Int] = [:]

    init(reader: LocalReader, repository: TransactionRepository, editingId: String? = nil,
         type: TransactionType = .expense, now: @escaping () -> Date = Date.init, calendar: Calendar = .current) {
        self.reader = reader
        self.repository = repository
        self.editingId = editingId
        self.now = now
        self.calendar = calendar
        storedType = type
        date = now()
    }

    var type: TransactionType {
        get { storedType }
        set {
            guard newValue != storedType else { return }
            storedType = newValue
            categoryId = nil
            refreshCategories()
        }
    }

    var amountText: String {
        get { storedAmountText }
        set { storedAmountText = AmountInput.sanitize(newValue, wholeOnly: isWholeOnly) }
    }

    var accountId: String? {
        get { storedAccountId }
        set {
            storedAccountId = newValue
            amountText = storedAmountText
        }
    }

    var isEditing: Bool { editingId != nil }

    var currency: String {
        accounts.first { $0.id == accountId }?.currency ?? DashboardViewModel.fallbackCurrency
    }

    var amount: Double? { AmountInput.parse(amountText, wholeOnly: isWholeOnly) }

    var latestDate: Date { max(now(), original?.transactionDate ?? .distantPast) }

    var canSave: Bool {
        guard amount != nil, categoryId != nil, accountId != nil, !savedDescription.isEmpty else { return false }
        guard isEditing else { return true }
        guard let original else { return false }
        return edit(from: original) != nil
    }

    func load() {
        do {
            allCategories = try reader.all(CategoryDTO.self)
            let allAccounts = try reader.all(AccountDTO.self)
            let start = calendar.date(byAdding: .day, value: -Self.usageWindowDays, to: now()) ?? now()
            usage = Dictionary(grouping: try reader.transactions(from: start, to: .distantFuture), by: \.categoryId)
                .mapValues(\.count)
            if let editingId {
                guard let row = try reader.transaction(id: editingId) else {
                    errorMessage = String(localized: "transactions.error.notFound")
                    return
                }
                original = row
                storedType = row.type
                accounts = Self.sortedByName(allAccounts.filter { $0.isActive || $0.id == row.accountId })
                isAvailable = true
                storedAccountId = row.accountId
                storedAmountText = format(abs(row.amount))
                loadedAmount = AmountInput.parse(storedAmountText, wholeOnly: isWholeOnly)
                categoryId = row.categoryId
                description = row.description
                date = row.transactionDate
            } else {
                accounts = Self.sortedByName(allAccounts.filter(\.isActive))
                isAvailable = !accounts.isEmpty
                accountId = try Self.defaultAccountId(among: accounts, reader: reader)
            }
            refreshCategories()
            errorMessage = nil
        } catch {
            errorMessage = String(localized: "errors.unexpected")
        }
    }

    func save() -> Bool {
        guard canSave, let amount, let categoryId, let accountId else { return false }
        do {
            if let editingId {
                guard let original, let edit = edit(from: original) else { return false }
                try repository.update(editingId, edit)
            } else {
                try repository.create(type: type, amount: signed(amount), description: savedDescription,
                                      categoryId: categoryId, accountId: accountId, date: savedDate)
            }
            errorMessage = nil
            return true
        } catch {
            errorMessage = Self.message(for: error)
            return false
        }
    }

    func delete() -> Bool {
        guard let editingId else { return false }
        do {
            try repository.delete(editingId)
            errorMessage = nil
            return true
        } catch {
            errorMessage = Self.message(for: error)
            return false
        }
    }

    static func defaultAccountId(among activeAccounts: [AccountDTO], reader: LocalReader) throws -> String? {
        let activeIds = Set(activeAccounts.map(\.id))
        if let id = try reader.settings()?.defaultAccountId, activeIds.contains(id) { return id }
        if let id = try reader.latestTransactions(limit: 1).first?.accountId, activeIds.contains(id) { return id }
        return activeAccounts.first?.id
    }

    static func message(for error: any Error) -> String {
        switch error as? TransactionRepository.RepositoryError {
        case .notFound: String(localized: "transactions.error.notFound")
        case .missingTransferCategories: String(localized: "transactions.error.transferUnavailable")
        case nil: String(localized: "errors.unexpected")
        }
    }

    private static func sortedByName(_ accounts: [AccountDTO]) -> [AccountDTO] {
        accounts.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    private static func isTransferCategory(_ category: CategoryDTO) -> Bool {
        category.isDefault && [TransactionRepository.outgoingTransferCategory,
                               TransactionRepository.incomingTransferCategory].contains(category.name)
    }

    private var isWholeOnly: Bool { AmountInput.isWholeOnly(currency: currency) }

    private var savedDescription: String {
        let trimmed = description.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.isEmpty else { return trimmed }
        return allCategories.first { $0.id == categoryId }?.name ?? trimmed
    }

    private var savedDate: Date { Self.savedDate(day: date, now: now(), calendar: calendar) }

    static func savedDate(day: Date, now: Date, calendar: Calendar) -> Date {
        let dayParts = calendar.dateComponents([.year, .month, .day], from: day)
        let time = calendar.dateComponents([.hour, .minute, .second], from: now)
        let parts = DateComponents(year: dayParts.year, month: dayParts.month, day: dayParts.day,
                                   hour: time.hour, minute: time.minute, second: time.second)
        return calendar.date(from: parts) ?? day
    }

    private func signed(_ amount: Double) -> Double {
        type == .expense ? -abs(amount) : abs(amount)
    }

    private func format(_ magnitude: Double) -> String {
        if isWholeOnly { return String(format: "%.0f", magnitude) }
        var text = String(format: "%.2f", magnitude)
        while text.hasSuffix("0") { text.removeLast() }
        if text.hasSuffix(".") { text.removeLast() }
        return text
    }

    private func edit(from original: TransactionDTO) -> TransactionRepository.Edit? {
        guard let amount, let categoryId, let accountId else { return nil }
        var edit = TransactionRepository.Edit()
        let signedAmount = signed(amount)
        if type != original.type {
            edit.type = type
            edit.categoryId = categoryId
            edit.amount = signedAmount
        }
        if amount != loadedAmount { edit.amount = signedAmount }
        if savedDescription != original.description { edit.description = savedDescription }
        if categoryId != original.categoryId { edit.categoryId = categoryId }
        if accountId != original.accountId { edit.accountId = accountId }
        if !calendar.isDate(date, inSameDayAs: original.transactionDate) { edit.date = savedDate }
        let isEmpty = edit.type == nil && edit.amount == nil && edit.description == nil
            && edit.categoryId == nil && edit.accountId == nil && edit.date == nil
        return isEmpty ? nil : edit
    }

    private func refreshCategories() {
        var options = allCategories
            .filter { $0.type == type.rawValue && !Self.isTransferCategory($0) }
            .sorted { lhs, rhs in
                let left = usage[lhs.id, default: 0]
                let right = usage[rhs.id, default: 0]
                if left != right { return left > right }
                return lhs.name.localizedStandardCompare(rhs.name) == .orderedAscending
            }
            .map { CategoryOption($0) }
        if let original, type == original.type, !options.contains(where: { $0.id == original.categoryId }),
           let current = allCategories.first(where: { $0.id == original.categoryId }) {
            options.append(CategoryOption(current))
        }
        categories = options
    }
}
