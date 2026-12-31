import Foundation
import Observation

@MainActor
@Observable
final class BudgetFormModel {
    private(set) var targets: [CategoryDTO] = []
    private(set) var errorMessage: String?
    var categoryId: String?
    var periodType: BudgetPeriodType = .monthly
    var endDate: Date
    var isRepeating = true {
        didSet { if !isRepeating { rollover = false } }
    }
    var rollover = false

    let isEditing: Bool
    let isReadOnly: Bool
    let currency: String
    let minimumEndDate: Date

    private var storedAmountText = ""
    @ObservationIgnored private let reader: LocalReader
    @ObservationIgnored private let repository: BudgetRepository
    @ObservationIgnored private let original: BudgetDTO?
    @ObservationIgnored private let now: () -> Date
    @ObservationIgnored private let calendar: Calendar

    init(
        reader: LocalReader, repository: BudgetRepository, editing: BudgetSeries? = nil,
        now: @escaping () -> Date = Date.init, calendar: Calendar = .autoupdatingCurrent
    ) {
        self.reader = reader
        self.repository = repository
        self.now = now
        self.calendar = calendar
        original = editing?.latest
        isEditing = editing != nil
        isReadOnly = editing?.status == .ended
        let parts = BudgetPeriod.utc.dateComponents([.year, .month, .day], from: BudgetPeriod.utcToday(now()))
        minimumEndDate = calendar.date(from: parts).map(calendar.startOfDay(for:)) ?? now()
        endDate = minimumEndDate
        let settings = try? reader.settings()
        currency = editing?.latest.currency ?? settings?.baseCurrency ?? DashboardViewModel.fallbackCurrency
        do {
            targets = try reader.all(CategoryDTO.self)
                .filter { $0.type == TransactionType.expense.rawValue && !$0.isSystemCategory }
                .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        } catch {
            errorMessage = String(localized: "errors.unexpected")
        }
        if let row = editing?.latest {
            categoryId = row.categoryId
            periodType = BudgetPeriodType(rawValue: row.periodType) ?? .monthly
            isRepeating = row.isRepeating
            rollover = row.rollover
            storedAmountText = AmountInput.format(row.amount, wholeOnly: AmountInput.isWholeOnly(currency: row.currency))
        }
    }

    var amountText: String {
        get { storedAmountText }
        set { storedAmountText = AmountInput.sanitize(newValue, wholeOnly: isWholeOnly) }
    }

    func apply(_ key: NumberPadKey) {
        amountText = AmountInput.applying(key, to: amountText, wholeOnly: isWholeOnly)
    }

    var editingEndDate: Date? {
        guard let original, original.periodType == BudgetPeriodType.custom.rawValue else { return nil }
        return original.periodEnd
    }

    var showsRepeat: Bool { periodType != .custom }

    var showsRollover: Bool { periodType != .custom && isRepeating }

    var validationMessage: String? {
        if let tooLarge = AmountInput.error(for: storedAmountText, wholeOnly: isWholeOnly) { return tooLarge }
        guard let amount, amount > 0 else { return String(localized: "validation.budget.amount") }
        return isDuplicate ? String(localized: "budgets.form.duplicate") : nil
    }

    var canSave: Bool {
        guard !isReadOnly, validationMessage == nil else { return false }
        if isEditing { return edit != nil }
        return periodType != .custom || endDate >= minimumEndDate
    }

    func save() -> Bool {
        guard canSave else { return false }
        do {
            if let original {
                if let edit {
                    try repository.update(
                        original.id, amount: edit.amount, rollover: edit.rollover,
                        isRepeating: edit.isRepeating)
                }
            } else if let amount {
                let new = NewBudget(
                    categoryId: categoryId, periodType: periodType, amount: amount,
                    rollover: showsRollover && rollover, isRepeating: showsRepeat && isRepeating,
                    periodEnd: periodType == .custom ? sentEndDate : nil)
                try repository.create(new, currency: currency, now: now())
            }
            errorMessage = nil
            return true
        } catch {
            errorMessage = String(localized: "errors.unexpected")
            return false
        }
    }

    func delete() -> Bool {
        guard let original else { return false }
        do {
            try repository.delete(seriesId: original.seriesId)
            errorMessage = nil
            return true
        } catch {
            errorMessage = String(localized: "errors.unexpected")
            return false
        }
    }

    func dismissError() {
        errorMessage = nil
    }

    var isWholeOnly: Bool { AmountInput.isWholeOnly(currency: currency) }

    private var amount: Decimal? { AmountInput.parse(storedAmountText, wholeOnly: isWholeOnly) }

    private var sentEndDate: Date {
        let parts = calendar.dateComponents([.year, .month, .day], from: endDate)
        return BudgetPeriod.utcDate(year: parts.year ?? 1970, month: parts.month ?? 1, day: parts.day ?? 1)
    }

    private var isDuplicate: Bool {
        guard !isEditing else { return false }
        let start = BudgetPeriod.bounds(periodType, now: now(), customEnd: periodType == .custom ? sentEndDate : nil).start
        let rows = (try? reader.all(BudgetDTO.self)) ?? []
        return rows.contains {
            $0.categoryId == categoryId && $0.periodType == periodType.rawValue && $0.periodStart == start
        }
    }

    private var edit: (amount: Decimal?, rollover: Bool?, isRepeating: Bool?)? {
        guard let original, let amount else { return nil }
        let amountChange = amount != original.amount ? amount : nil
        let isCustom = periodType == .custom
        let repeatChange = !isCustom && isRepeating != original.isRepeating ? isRepeating : nil
        let rolloverChange = !isCustom && rollover != original.rollover ? rollover : nil
        guard amountChange != nil || repeatChange != nil || rolloverChange != nil else { return nil }
        return (amountChange, rolloverChange, repeatChange)
    }
}
