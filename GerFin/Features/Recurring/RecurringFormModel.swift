import Foundation
import Observation

@MainActor
@Observable
final class RecurringFormModel {
    private(set) var categories: [CategoryOption] = []
    private(set) var accounts: [AccountDTO] = []
    private(set) var errorMessage: String?
    private(set) var isActive = true
    private(set) var startDate = Date()
    var description = ""
    var categoryId: String?
    var frequency: RecurrenceFrequency = .monthly
    var endDate: Date?
    var isExcludedFromReports = false

    private var storedAmountText = ""
    private var storedAccountId: String?
    private var original: RecurringTransactionDTO?
    private var loadedAmount: Decimal?

    @ObservationIgnored private let reader: LocalReader
    @ObservationIgnored private let repository: RecurringRepository
    @ObservationIgnored private let editingId: String
    @ObservationIgnored private let now: () -> Date
    @ObservationIgnored private let calendar: Calendar

    init(
        reader: LocalReader, repository: RecurringRepository, editingId: String,
        now: @escaping () -> Date = Date.init, calendar: Calendar = .current
    ) {
        self.reader = reader
        self.repository = repository
        self.editingId = editingId
        self.now = now
        self.calendar = calendar
    }

    var amountText: String {
        get { storedAmountText }
        set { storedAmountText = AmountInput.sanitize(newValue, wholeOnly: isWholeOnly) }
    }

    func apply(_ key: NumberPadKey) {
        amountText = AmountInput.applying(key, to: amountText, wholeOnly: isWholeOnly)
    }

    var accountId: String? {
        get { storedAccountId }
        set {
            storedAccountId = newValue
            amountText = storedAmountText
        }
    }

    var type: TransactionType? { original?.type }

    var currency: String {
        accounts.first { $0.id == accountId }?.currency ?? DashboardViewModel.fallbackCurrency
    }

    var descriptionError: String? { Validators.descriptionLengthError(savedDescription) }

    var canSave: Bool {
        guard let original, let amount, amount > 0, categoryId != nil, accountId != nil, !savedDescription.isEmpty,
            endDateError == nil, descriptionError == nil
        else {
            return false
        }
        return edit(from: original) != nil
    }

    var resumeBlockedReason: String? {
        guard let original, !original.isActive, let frequency = RecurrenceFrequency(rawValue: original.frequency),
            let endDate = original.endDate
        else { return nil }
        let from = original.nextDueDate.map { Self.utcDay($0) > Self.utcDay(today) ? $0 : today } ?? today
        let next = RecurrenceSchedule.firstOccurrence(onOrAfter: from, start: original.startDate, frequency: frequency)
        return Self.utcDay(next) > Self.utcDay(endDate) ? String(localized: "recurring.resume.unavailable") : nil
    }

    var canResume: Bool {
        guard let original else { return false }
        return !original.isActive && resumeBlockedReason == nil
    }

    var minimumEndDate: Date {
        original?.nextDueDate.map(localDay) ?? calendar.startOfDay(for: now())
    }

    var endDateError: String? {
        guard let original, let nextDue = original.nextDueDate, let endDate else { return nil }
        let wire = RecurrenceSchedule.wireDay(endDate, calendar: calendar)
        if let stored = original.endDate, Self.utcDay(wire) == Self.utcDay(stored) { return nil }
        return Self.utcDay(wire) < Self.utcDay(nextDue) ? String(localized: "validation.recurring.endBeforeNext") : nil
    }

    func addEndDate() {
        endDate = minimumEndDate
    }

    func load() {
        do {
            guard let row = try reader.all(RecurringTransactionDTO.self).first(where: { $0.id == editingId }) else {
                errorMessage = String(localized: "transactions.error.notFound")
                return
            }
            let hiddenIds = try reader.hiddenCategoryIds()
            let allCategories = try reader.all(CategoryDTO.self)
            accounts = try reader.all(AccountDTO.self).filter { $0.isActive || $0.id == row.accountId }.sortedByName()
            var options =
                allCategories
                .filter { $0.type == row.type.rawValue && !$0.isSystemCategory }
                .filter { !hiddenIds.contains($0.id) && !($0.parentId.map(hiddenIds.contains) ?? false) }
                .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
                .map { CategoryOption($0) }
            if !options.contains(where: { $0.id == row.categoryId }),
                let current = allCategories.first(where: { $0.id == row.categoryId })
            {
                options.append(CategoryOption(current))
            }
            categories = options
            apply(row)
            errorMessage = nil
        } catch {
            errorMessage = String(localized: "errors.unexpected")
        }
    }

    func save() -> Bool {
        guard canSave, let original, let edit = edit(from: original) else { return false }
        return perform { try repository.update(editingId, edit) }
    }

    func pause() -> Bool {
        perform { try repository.setActive(editingId, false, today: today) }
    }

    func resume() -> Bool {
        guard canResume else {
            errorMessage = resumeBlockedReason ?? String(localized: "errors.unexpected")
            return false
        }
        return perform { try repository.setActive(editingId, true, today: today) }
    }

    func delete() -> Bool {
        perform { try repository.delete(editingId) }
    }

    func dismissError() {
        errorMessage = nil
    }

    private var today: Date { RecurrenceSchedule.wireDay(now(), calendar: BudgetPeriod.utc) }

    var isWholeOnly: Bool { AmountInput.isWholeOnly(currency: currency) }

    private var amount: Decimal? { AmountInput.parse(storedAmountText, wholeOnly: isWholeOnly) }

    private var savedDescription: String { description.trimmingCharacters(in: .whitespacesAndNewlines) }

    private func perform(_ action: () throws -> Void) -> Bool {
        do {
            try action()
            errorMessage = nil
            refreshOriginal()
            return true
        } catch RecurringRepository.RepositoryError.ended {
            errorMessage = String(localized: "recurring.resume.unavailable")
            return false
        } catch {
            errorMessage = String(localized: "errors.unexpected")
            return false
        }
    }

    private func refreshOriginal() {
        guard let row = try? reader.all(RecurringTransactionDTO.self).first(where: { $0.id == editingId }) else { return }
        original = row
        isActive = row.isActive
    }

    private func apply(_ row: RecurringTransactionDTO) {
        original = row
        isActive = row.isActive
        startDate = row.startDate
        storedAccountId = row.accountId
        storedAmountText = AmountInput.format(abs(row.amount), wholeOnly: isWholeOnly)
        loadedAmount = AmountInput.parse(storedAmountText, wholeOnly: isWholeOnly)
        categoryId = row.categoryId
        description = row.description
        frequency = RecurrenceFrequency(rawValue: row.frequency) ?? .monthly
        endDate = row.endDate.map(localDay)
        isExcludedFromReports = row.isExcludedFromReports
    }

    private func localDay(_ date: Date) -> Date {
        let parts = BudgetPeriod.utc.dateComponents([.year, .month, .day], from: date)
        return calendar.date(from: parts) ?? date
    }

    private static func utcDay(_ date: Date) -> Date {
        BudgetPeriod.utc.startOfDay(for: date)
    }

    private func edit(from original: RecurringTransactionDTO) -> RecurringRepository.Edit? {
        guard let amount, let categoryId, let accountId else { return nil }
        var edit = RecurringRepository.Edit()
        if amount != loadedAmount { edit.amount = amount }
        if savedDescription != original.description { edit.description = savedDescription }
        if categoryId != original.categoryId { edit.categoryId = categoryId }
        if accountId != original.accountId { edit.accountId = accountId }
        if frequency.rawValue != original.frequency { edit.frequency = frequency }
        if isExcludedFromReports != original.isExcludedFromReports { edit.isExcludedFromReports = isExcludedFromReports }
        switch (endDate, original.endDate) {
        case (nil, .some): edit.endDate = .clear
        case (.some(let picked), nil): edit.endDate = .set(RecurrenceSchedule.wireDay(picked, calendar: calendar))
        case (.some(let picked), .some(let stored)):
            let wire = RecurrenceSchedule.wireDay(picked, calendar: calendar)
            if Self.utcDay(wire) != Self.utcDay(stored) { edit.endDate = .set(wire) }
        case (nil, nil): break
        }
        let isEmpty =
            edit.amount == nil && edit.description == nil && edit.categoryId == nil
            && edit.accountId == nil && edit.frequency == nil && edit.endDate == nil
            && edit.isExcludedFromReports == nil
        return isEmpty ? nil : edit
    }
}
