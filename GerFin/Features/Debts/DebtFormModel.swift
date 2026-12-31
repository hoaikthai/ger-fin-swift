import Foundation
import Observation

@MainActor
@Observable
final class DebtFormModel {
    static let maxPersonNameLength = 100

    private(set) var errorMessage: String?
    private(set) var accounts: [AccountDTO] = []
    private(set) var currencyChoices: [String] = []
    private(set) var selectedPersonId: String?
    var kind: DebtKind = .lent
    var createsTransaction = true
    var date: Date
    var description = ""

    private var storedAmountText = ""
    private var storedAccountId: String?
    private var storedCurrency = DashboardViewModel.fallbackCurrency
    private var storedPersonQuery = ""
    private var people: [PersonDTO] = []

    @ObservationIgnored private let repository: DebtRepository
    @ObservationIgnored private let now: () -> Date

    init(reader: LocalReader, repository: DebtRepository, now: @escaping () -> Date = Date.init) {
        self.repository = repository
        self.now = now
        date = now()
        do {
            people = try reader.people().sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
            accounts = try reader.all(AccountDTO.self).filter(\.isActive).sortedByName()
            storedAccountId = try TransactionFormModel.defaultAccountId(among: accounts, reader: reader)
            let base = try reader.settings()?.baseCurrency ?? DashboardViewModel.fallbackCurrency
            storedCurrency = base
            currencyChoices = CurrencyChoices.codes(rates: try reader.rates(), baseCurrency: base)
        } catch {
            errorMessage = String(localized: "errors.unexpected")
        }
        if accounts.isEmpty { createsTransaction = false }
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

    var currency: String {
        get { storedCurrency }
        set {
            storedCurrency = newValue
            amountText = storedAmountText
        }
    }

    var personQuery: String {
        get { storedPersonQuery }
        set {
            storedPersonQuery = newValue
            if let selected = people.first(where: { $0.id == selectedPersonId }),
                selected.name != newValue
            {
                selectedPersonId = nil
            }
        }
    }

    var activeCurrency: String {
        if usesAccount, let account = accounts.first(where: { $0.id == accountId }) { return account.currency }
        return storedCurrency
    }

    var usesAccount: Bool { createsTransaction && accountId != nil }

    var amount: Decimal? { AmountInput.parse(amountText, wholeOnly: isWholeOnly) }

    func apply(_ key: NumberPadKey) {
        amountText = AmountInput.applying(key, to: amountText, wholeOnly: isWholeOnly)
    }

    var personMatches: [PersonDTO] {
        let query = trimmedQuery
        guard selectedPersonId == nil, !query.isEmpty else { return [] }
        return people.filter { $0.name.localizedCaseInsensitiveContains(query) }
    }

    var personError: String? {
        if trimmedQuery.count > Self.maxPersonNameLength { return String(localized: "debts.validation.personLength") }
        guard trimmedQuery.isEmpty, amount != nil else { return nil }
        return String(localized: "debts.validation.person")
    }

    var descriptionError: String? { Validators.descriptionLengthError(trimmedDescription) }

    var canSave: Bool {
        amount != nil && !trimmedQuery.isEmpty && trimmedQuery.count <= Self.maxPersonNameLength
            && descriptionError == nil
    }

    func select(_ person: PersonDTO) {
        selectedPersonId = person.id
        storedPersonQuery = person.name
    }

    func save() -> Bool {
        guard canSave, let amount else { return false }
        let choice: PersonChoice = selectedPersonId.map(PersonChoice.existing) ?? .new(trimmedQuery)
        let settlement: Settlement = usesAccount ? .account(accountId ?? "") : .currency(storedCurrency)
        do {
            try repository.create(
                kind: kind, amount: amount, person: choice, settlement: settlement, date: date,
                description: trimmedDescription)
            errorMessage = nil
            return true
        } catch {
            errorMessage = TransactionFormModel.message(for: error, currency: activeCurrency)
            return false
        }
    }

    func dismissError() {
        errorMessage = nil
    }

    var latestDate: Date { max(now(), date) }

    var isWholeOnly: Bool { AmountInput.isWholeOnly(currency: activeCurrency) }
    private var trimmedQuery: String { storedPersonQuery.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var trimmedDescription: String { description.trimmingCharacters(in: .whitespacesAndNewlines) }
}
