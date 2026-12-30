import Foundation
import Observation

@MainActor
@Observable
final class TransferFormModel {
    private(set) var accounts: [AccountDTO] = []
    private(set) var accountUses: [String: Int] = [:]
    private(set) var isAvailable = false
    private(set) var errorMessage: String?
    private(set) var showsFee = false
    var hasFee = false
    var description = ""
    var date: Date
    var selectedEventId: String?

    private var storedFromId: String?
    private var storedToId: String?
    private var storedAmountText = ""
    private var storedReceivedText = ""
    private var storedFeeText = ""

    @ObservationIgnored private let reader: LocalReader
    @ObservationIgnored private let repository: TransactionRepository
    @ObservationIgnored private let now: () -> Date
    @ObservationIgnored private let calendar: Calendar
    @ObservationIgnored private var allEvents: [EventDTO] = []

    init(
        reader: LocalReader, repository: TransactionRepository,
        now: @escaping () -> Date = Date.init, calendar: Calendar = .current
    ) {
        self.reader = reader
        self.repository = repository
        self.now = now
        self.calendar = calendar
        date = now()
    }

    var fromAccountId: String? {
        get { storedFromId }
        set {
            storedFromId = newValue
            if newValue != nil, storedToId == newValue { storedToId = nil }
            amountText = storedAmountText
            feeText = storedFeeText
        }
    }

    var toAccountId: String? {
        get { storedToId }
        set {
            storedToId = newValue
            receivedText = storedReceivedText
        }
    }

    var amountText: String {
        get { storedAmountText }
        set { storedAmountText = AmountInput.sanitize(newValue, wholeOnly: isWholeOnly(fromCurrency)) }
    }

    var receivedText: String {
        get { storedReceivedText }
        set { storedReceivedText = AmountInput.sanitize(newValue, wholeOnly: isWholeOnly(toCurrency)) }
    }

    var feeText: String {
        get { storedFeeText }
        set { storedFeeText = AmountInput.sanitize(newValue, wholeOnly: isWholeOnly(fromCurrency)) }
    }

    var toAccounts: [AccountDTO] { accounts.filter { $0.id != storedFromId } }

    var fromCurrency: String { currency(of: storedFromId) }

    var toCurrency: String { currency(of: storedToId) }

    var needsReceivedAmount: Bool {
        storedFromId != nil && storedToId != nil && fromCurrency != toCurrency
    }

    var eventOptions: [EventDTO] {
        EventPickerOptions.make(events: allEvents, date: date, selectedId: selectedEventId, calendar: calendar)
    }

    var latestDate: Date { now() }

    var descriptionError: String? {
        Validators.descriptionLengthError(description.trimmingCharacters(in: .whitespacesAndNewlines))
    }

    var canSave: Bool {
        guard descriptionError == nil else { return false }
        guard let storedFromId, let storedToId, storedFromId != storedToId else { return false }
        guard amount != nil else { return false }
        if hasFee, fee == nil { return false }
        return !needsReceivedAmount || receivedAmount != nil
    }

    func load() {
        do {
            let active = try reader.all(AccountDTO.self).filter(\.isActive)
            let start = calendar.date(byAdding: .day, value: -TransactionFormModel.usageWindowDays, to: now()) ?? now()
            accountUses = Dictionary(
                grouping: try reader.transactions(from: start, to: .distantFuture), by: \.accountId
            ).mapValues(\.count)
            accounts = active.sortedByUsage(accountUses)
            isAvailable = accounts.count >= 2
            allEvents = try reader.events()
            showsFee = try repository.feeCategoryId() != nil
            fromAccountId = try TransactionFormModel.defaultAccountId(among: accounts, reader: reader)
            errorMessage = nil
        } catch {
            errorMessage = String(localized: "errors.unexpected")
        }
    }

    func save() -> Bool {
        guard canSave, let storedFromId, let storedToId, let amount else { return false }
        let trimmed = description.trimmingCharacters(in: .whitespacesAndNewlines)
        let text = trimmed.isEmpty ? String(localized: "transactions.transferDescription") : trimmed
        do {
            _ = try repository.transfer(
                from: storedFromId, to: storedToId, amount: amount,
                destinationAmount: needsReceivedAmount ? receivedAmount : nil,
                description: text,
                date: TransactionFormModel.savedDate(day: date, now: now(), calendar: calendar),
                eventId: selectedEventId,
                fee: hasFee ? fee : nil)
            errorMessage = nil
            return true
        } catch {
            errorMessage = TransactionFormModel.message(for: error)
            return false
        }
    }

    private var amount: Decimal? {
        AmountInput.parse(storedAmountText, wholeOnly: isWholeOnly(fromCurrency))
    }

    private var fee: Decimal? {
        AmountInput.parse(storedFeeText, wholeOnly: isWholeOnly(fromCurrency))
    }

    private var receivedAmount: Decimal? {
        AmountInput.parse(storedReceivedText, wholeOnly: isWholeOnly(toCurrency))
    }

    private func currency(of id: String?) -> String {
        accounts.first { $0.id == id }?.currency ?? DashboardViewModel.fallbackCurrency
    }

    private func isWholeOnly(_ currency: String) -> Bool {
        AmountInput.isWholeOnly(currency: currency)
    }
}
