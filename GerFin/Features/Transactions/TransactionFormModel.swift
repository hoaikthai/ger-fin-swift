import Foundation
import Observation

@MainActor
@Observable
final class TransactionFormModel {
    static let usageWindowDays = 30

    private(set) var topCategories: [CategoryOption] = []
    private(set) var categoryGroups: [CategoryGroup] = []
    private(set) var accounts: [AccountDTO] = []
    private(set) var accountUses: [String: Int] = [:]
    private(set) var isAvailable = false
    private(set) var errorMessage: String?
    private(set) var debtPersonName: String?
    private(set) var isDebtLinked = false
    var categoryId: String? {
        didSet { if categoryId != oldValue { refreshCategories() } }
    }
    var description = ""
    var date: Date
    var repeatFrequency: RecurrenceFrequency?
    var endDate: Date?
    var isExcludedFromReports = false
    var selectedEventId: String?

    private var storedType: TransactionType
    private var storedAmountText = ""
    private var storedAccountId: String?
    private var original: TransactionDTO?
    private var loadedAmount: Decimal?

    @ObservationIgnored private let reader: LocalReader
    @ObservationIgnored private let repository: TransactionRepository
    @ObservationIgnored private let recurring: RecurringRepository?
    @ObservationIgnored private let editingId: String?
    @ObservationIgnored private let now: () -> Date
    @ObservationIgnored private let calendar: Calendar
    @ObservationIgnored private var allCategories: [CategoryDTO] = []
    @ObservationIgnored private var allEvents: [EventDTO] = []
    @ObservationIgnored private var usage: [String: [String: Int]] = [:]
    @ObservationIgnored private var hiddenIds: Set<String> = []

    init(
        reader: LocalReader, repository: TransactionRepository, recurring: RecurringRepository? = nil,
        editingId: String? = nil, type: TransactionType = .expense, now: @escaping () -> Date = Date.init, calendar: Calendar = .current
    ) {
        self.reader = reader
        self.repository = repository
        self.recurring = recurring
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
            refreshCategories()
        }
    }

    var isEditing: Bool { editingId != nil }

    var currency: String {
        accounts.first { $0.id == accountId }?.currency ?? DashboardViewModel.fallbackCurrency
    }

    var amount: Decimal? { AmountInput.parse(amountText, wholeOnly: isWholeOnly) }

    var eventOptions: [EventDTO] {
        EventPickerOptions.make(events: allEvents, date: date, selectedId: selectedEventId, calendar: calendar)
    }

    var latestDate: Date { max(now(), original?.transactionDate ?? .distantPast) }

    var showsRepeat: Bool { !isEditing && recurring != nil }

    var nextDueDate: Date? {
        guard showsRepeat, let repeatFrequency else { return nil }
        return RecurrenceSchedule.firstDue(
            start: RecurrenceSchedule.wireDay(date, calendar: calendar),
            today: RecurrenceSchedule.wireDay(now(), calendar: calendar),
            frequency: repeatFrequency)
    }

    var repeatError: String? {
        guard let nextDueDate, let endDate,
            RecurrenceSchedule.wireDay(endDate, calendar: calendar) < nextDueDate
        else { return nil }
        return String(localized: "validation.recurring.endBeforeNext")
    }

    var canMakeRule: Bool {
        guard let original else { return false }
        return !isDebtLinked && !original.isTransferLeg
    }

    var rulePrefill: (keyword: String, categoryId: String?) {
        let trimmed = (original?.description ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        var keyword = ""
        var scalars = 0
        for character in trimmed {
            scalars += character.unicodeScalars.count
            if scalars > CategoryRuleRepository.keywordLimit { break }
            keyword.append(character)
        }
        return (keyword, categoryId)
    }

    var descriptionError: String? { Validators.descriptionLengthError(savedDescription) }

    var canSave: Bool {
        guard amount != nil, categoryId != nil, accountId != nil, !savedDescription.isEmpty,
            descriptionError == nil
        else { return false }
        guard repeatError == nil else { return false }
        guard isEditing else { return true }
        guard let original else { return false }
        return edit(from: original) != nil
    }

    func load() {
        do {
            allCategories = try reader.all(CategoryDTO.self)
            hiddenIds = try reader.hiddenCategoryIds()
            allEvents = try reader.events()
            let allAccounts = try reader.all(AccountDTO.self)
            let start = calendar.date(byAdding: .day, value: -Self.usageWindowDays, to: now()) ?? now()
            let recent = try reader.transactions(from: start, to: .distantFuture)
            accountUses = Dictionary(grouping: recent, by: \.accountId).mapValues(\.count)
            usage = Dictionary(grouping: recent, by: \.accountId)
                .mapValues { Dictionary(grouping: $0, by: \.categoryId).mapValues(\.count) }
            if let editingId {
                guard let row = try reader.transaction(id: editingId) else {
                    errorMessage = String(localized: "transactions.error.notFound")
                    return
                }
                original = row
                storedType = row.type
                accounts = allAccounts.filter { $0.isActive || $0.id == row.accountId }.sortedByUsage(accountUses)
                isAvailable = true
                storedAccountId = row.accountId
                storedAmountText = AmountInput.format(abs(row.amount), wholeOnly: isWholeOnly)
                loadedAmount = AmountInput.parse(storedAmountText, wholeOnly: isWholeOnly)
                categoryId = row.categoryId
                description = row.description
                date = row.transactionDate
                isExcludedFromReports = row.isExcludedFromReports
                selectedEventId = reader.liveEventId(of: row, events: allEvents)
                let entry = try reader.debtEntry(transactionId: editingId)
                isDebtLinked = entry != nil
                debtPersonName = try entry.flatMap { entry in
                    try reader.people().first { $0.id == entry.personId }?.name
                }
            } else {
                accounts = allAccounts.filter(\.isActive).sortedByUsage(accountUses)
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
                try repository.create(
                    type: type, amount: signed(amount), description: savedDescription,
                    categoryId: categoryId, accountId: accountId, date: savedDate,
                    isExcludedFromReports: isExcludedFromReports,
                    eventId: selectedEventId,
                    recurringTransactionId: try createTemplate(
                        amount: amount, categoryId: categoryId,
                        accountId: accountId)?.id)
            }
            errorMessage = nil
            return true
        } catch {
            errorMessage = Self.message(for: error, currency: currency)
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
        return activeAccounts.sortedByName().first?.id
    }

    static func message(for error: any Error, currency: String = DashboardViewModel.fallbackCurrency) -> String {
        if let debtError = error as? DebtError { return debtMessage(for: debtError, currency: currency) }
        return repositoryMessage(for: error)
    }

    private static func debtMessage(for error: DebtError, currency: String) -> String {
        switch error {
        case .exceedsBalance(let owed):
            String(localized: "debts.error.exceedsBalance \(Formatters.currency(owed, code: currency))")
        case .notFound: String(localized: "errors.notFound")
        case .missingDebtCategory: String(localized: "debts.error.missingDebtCategory")
        case .nothingOwed: String(localized: "debts.error.nothingOwed")
        case .currencyMismatch: String(localized: "debts.error.currencyMismatch")
        case .lockedField: String(localized: "debts.error.lockedField")
        }
    }

    private static func repositoryMessage(for error: any Error) -> String {
        switch error as? TransactionRepository.RepositoryError {
        case .notFound: String(localized: "transactions.error.notFound")
        case .missingTransferCategories: String(localized: "transactions.error.transferUnavailable")
        case .missingFeeCategory: String(localized: "transactions.error.feeUnavailable")
        case nil: String(localized: "errors.unexpected")
        }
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
        let parts = DateComponents(
            year: dayParts.year, month: dayParts.month, day: dayParts.day,
            hour: time.hour, minute: time.minute, second: time.second)
        return calendar.date(from: parts) ?? day
    }

    private func createTemplate(amount: Decimal, categoryId: String, accountId: String) throws -> RecurringTransactionDTO? {
        guard showsRepeat, let recurring, let repeatFrequency else { return nil }
        let new = NewRecurring(
            type: type, amount: abs(amount), description: savedDescription,
            categoryId: categoryId, accountId: accountId, frequency: repeatFrequency,
            startDate: RecurrenceSchedule.wireDay(date, calendar: calendar),
            endDate: endDate.map { RecurrenceSchedule.wireDay($0, calendar: calendar) },
            isExcludedFromReports: isExcludedFromReports)
        return try recurring.create(new, today: RecurrenceSchedule.wireDay(now(), calendar: calendar))
    }

    private func signed(_ amount: Decimal) -> Decimal {
        type == .expense ? -abs(amount) : abs(amount)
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
        if isExcludedFromReports != original.isExcludedFromReports { edit.isExcludedFromReports = isExcludedFromReports }
        let originalEventId = reader.liveEventId(of: original, events: allEvents)
        if selectedEventId != originalEventId {
            edit.eventId = selectedEventId.map { .set($0) } ?? .clear
        }
        let isEmpty =
            edit.type == nil && edit.amount == nil && edit.description == nil
            && edit.categoryId == nil && edit.accountId == nil && edit.date == nil
            && edit.isExcludedFromReports == nil && edit.eventId == nil
        return isEmpty ? nil : edit
    }

    private func refreshCategories() {
        var candidates =
            allCategories
            .filter { $0.type == type.rawValue && !$0.isSystemCategory }
            .filter { !hiddenIds.contains($0.id) && !($0.parentId.map(hiddenIds.contains) ?? false) }
        if let original, type == original.type, !candidates.contains(where: { $0.id == original.categoryId }),
            let current = allCategories.first(where: { $0.id == original.categoryId })
        {
            candidates.append(current)
        }
        topCategories = CategorySuggestions.top(
            candidates, usage: accountId.flatMap { usage[$0] } ?? [:], selectedId: categoryId)
        categoryGroups = CategorySuggestions.groups(
            candidates, usage: accountId.flatMap { usage[$0] } ?? [:])
    }
}
