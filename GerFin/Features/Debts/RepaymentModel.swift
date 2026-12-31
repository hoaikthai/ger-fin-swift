import Foundation
import Observation

@MainActor
@Observable
final class RepaymentModel {
    private(set) var errorMessage: String?
    private(set) var accounts: [AccountDTO] = []
    var date: Date
    var description = ""

    private var storedAmountText: String
    var accountId: String?

    let balance: DebtBalance

    @ObservationIgnored private let repository: DebtRepository
    @ObservationIgnored private let now: () -> Date

    init(
        balance: DebtBalance, reader: LocalReader, repository: DebtRepository,
        now: @escaping () -> Date = Date.init
    ) {
        self.balance = balance
        self.repository = repository
        self.now = now
        date = now()
        storedAmountText = AmountInput.format(
            abs(balance.amount), wholeOnly: AmountInput.isWholeOnly(currency: balance.currency))
        do {
            accounts = try reader.all(AccountDTO.self)
                .filter { $0.isActive && $0.currency == balance.currency }
                .sortedByName()
            accountId = try TransactionFormModel.defaultAccountId(among: accounts, reader: reader)
        } catch {
            errorMessage = String(localized: "errors.unexpected")
        }
    }

    var title: String {
        let name = balance.person.name
        return balance.amount > 0
            ? String(localized: "debts.repayment.collected \(name)")
            : String(localized: "debts.repayment.repaid \(name)")
    }

    var currency: String { balance.currency }

    var openBalanceText: String {
        let formatted = Formatters.currency(abs(balance.amount), code: balance.currency)
        return String(localized: "debts.repayment.openBalance \(formatted)")
    }

    var amountText: String {
        get { storedAmountText }
        set { storedAmountText = AmountInput.sanitize(newValue, wholeOnly: isWholeOnly) }
    }

    var amount: Decimal? { AmountInput.parse(amountText, wholeOnly: isWholeOnly) }

    func apply(_ key: NumberPadKey) {
        amountText = AmountInput.applying(key, to: amountText, wholeOnly: isWholeOnly)
    }

    var hasAccount: Bool { !accounts.isEmpty }

    var noAccountMessage: String? {
        guard !hasAccount else { return nil }
        let code = balance.currency
        return String(localized: "debts.repayment.noAccount \(code)")
    }

    var descriptionError: String? { Validators.descriptionLengthError(trimmedDescription) }

    var canSave: Bool {
        guard let amount, accountId != nil, hasAccount, descriptionError == nil else { return false }
        return amount <= abs(balance.amount)
    }

    func save() -> Bool {
        guard canSave, let amount, let accountId else { return false }
        do {
            try repository.recordRepayment(
                personId: balance.person.id, currency: balance.currency, amount: amount,
                accountId: accountId, date: date, description: trimmedDescription)
            errorMessage = nil
            return true
        } catch {
            errorMessage = TransactionFormModel.message(for: error, currency: balance.currency)
            return false
        }
    }

    func dismissError() {
        errorMessage = nil
    }

    var latestDate: Date { max(now(), date) }

    var isWholeOnly: Bool { AmountInput.isWholeOnly(currency: balance.currency) }
    private var trimmedDescription: String { description.trimmingCharacters(in: .whitespacesAndNewlines) }
}
