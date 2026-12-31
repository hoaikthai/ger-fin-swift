import Foundation

enum ShortcutOutcome: Equatable {
    case added(TransactionDTO, categoryName: String, original: ParsedAmount?)
    case alreadyAdded(TransactionDTO)
}

@MainActor
final class ShortcutTransactionService {
    static let descriptionLimit = 255

    private struct Parsed {
        let amount: Decimal
        let currency: String
        let type: TransactionType
        let text: String
        let base: String
    }

    private let reader: LocalReader
    private let transactions: TransactionRepository
    private let recent: RecentShortcutSaves
    private let isSignedIn: () -> Bool
    private let now: () -> Date

    init(
        reader: LocalReader, transactions: TransactionRepository, recent: RecentShortcutSaves,
        isSignedIn: @escaping () -> Bool, now: @escaping () -> Date = Date.init
    ) {
        self.reader = reader
        self.transactions = transactions
        self.recent = recent
        self.isSignedIn = isSignedIn
        self.now = now
    }

    func add(_ request: ShortcutRequest) throws -> ShortcutOutcome {
        guard isSignedIn() else { throw ShortcutError.signedOut }
        guard let account = try reader.all(AccountDTO.self).first(where: { $0.id == request.accountId && $0.isActive })
        else { throw ShortcutError.accountUnavailable }
        let accountCurrency = account.currency.uppercased()
        let rates = try reader.rates()
        let parsed = try parse(request.source, currency: accountCurrency, known: Set(rates.keys).union([accountCurrency]))
        var amount = parsed.amount
        var original: ParsedAmount?
        if parsed.currency != accountCurrency {
            amount = try convert(parsed, to: accountCurrency, rates: rates)
            original = ParsedAmount(amount: parsed.amount, currency: parsed.currency)
        }
        if let existing = try duplicate(accountId: account.id, type: parsed.type, amount: amount) {
            return .alreadyAdded(existing)
        }
        let category = try category(for: request.categoryId, type: parsed.type, text: parsed.text)
        let date = now()
        let row = try transactions.create(
            type: parsed.type, amount: parsed.type == .expense ? -amount : amount,
            description: Self.description(base: parsed.base, original: original), categoryId: category.id,
            accountId: account.id, date: date)
        recent.record(
            RecentShortcutSaves.Entry(
                transactionId: row.id, accountId: account.id, type: parsed.type, amount: amount, savedAt: date))
        return .added(row, categoryName: category.name, original: original)
    }

    static func description(base: String, original: ParsedAmount?) -> String {
        let suffix = original.map { " · \(formatted($0.amount, currency: $0.currency)) \($0.currency)" } ?? ""
        var room = descriptionLimit - suffix.unicodeScalars.count
        var head = ""
        for character in base {
            let size = character.unicodeScalars.count
            guard size <= room else { break }
            head.append(character)
            room -= size
        }
        return head + suffix
    }

    private func duplicate(accountId: String, type: TransactionType, amount: Decimal) throws -> TransactionDTO? {
        var live: [String: TransactionDTO] = [:]
        var readError: (any Error)?
        let entry = recent.duplicate(accountId: accountId, type: type, amount: amount) { id in
            do {
                guard let row = try self.reader.transaction(id: id) else { return false }
                live[id] = row
                return true
            } catch {
                readError = error
                return false
            }
        }
        if let readError { throw readError }
        return entry.flatMap { live[$0.transactionId] }
    }

    private static func formatted(_ amount: Decimal, currency: String) -> String {
        amount.formatted(
            .number.locale(Locale(identifier: "en_US_POSIX")).grouping(.never)
                .precision(.fractionLength(AmountInput.isWholeOnly(currency: currency) ? 0 : 2)))
    }

    private func parse(_ source: ShortcutSource, currency: String, known: Set<String>) throws -> Parsed {
        switch source {
        case .applePay(let amountText, let merchant):
            guard let parsed = ShortcutAmountParser.parse(amountText, defaultCurrency: currency, knownCurrencies: known)
            else { throw ShortcutError.noAmount }
            let name = merchant.map(Self.collapsed) ?? ""
            return Parsed(
                amount: parsed.amount, currency: parsed.currency, type: .expense, text: name,
                base: name.isEmpty ? String(localized: "shortcuts.applePay.defaultDescription") : name)
        case .notification(let text):
            switch NotificationTransactionParser.parse(text, defaultCurrency: currency, knownCurrencies: known) {
            case .failure(let failure):
                throw ShortcutError(failure)
            case .success(let parsed):
                return Parsed(
                    amount: parsed.amount, currency: parsed.currency, type: parsed.type, text: text,
                    base: Self.collapsed(text))
            }
        }
    }

    private static func collapsed(_ text: String) -> String {
        text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    private func convert(_ parsed: Parsed, to currency: String, rates: [String: Double]) throws -> Decimal {
        if let missing = [parsed.currency, currency].first(where: { $0 != "USD" && (rates[$0] ?? 0) == 0 }) {
            throw ShortcutError.missingRate(missing)
        }
        guard let converted = CurrencyConverter(rates: rates).convert(parsed.amount, from: parsed.currency, to: currency)
        else { throw ShortcutError.missingRate(parsed.currency) }
        var value = converted
        var rounded = Decimal()
        NSDecimalRound(&rounded, &value, AmountInput.isWholeOnly(currency: currency) ? 0 : 2, .plain)
        guard rounded > 0 else { throw ShortcutError.noAmount }
        return rounded
    }

    private func category(for explicitId: String?, type: TransactionType, text: String) throws -> CategoryDTO {
        let hidden = try reader.hiddenCategoryIds()
        let visible = try reader.all(CategoryDTO.self).filter { !hidden.contains($0.id) }
        if let explicitId {
            guard let category = visible.first(where: { $0.id == explicitId }) else { throw ShortcutError.noCategory }
            guard category.type == type.rawValue else { throw ShortcutError.categoryTypeMismatch }
            return category
        }
        if let rule = CategoryRuleMatcher.match(
            text: text, type: type, rules: try reader.categoryRules(), categories: visible, hiddenIds: hidden),
            let category = visible.first(where: { $0.id == rule.categoryId })
        {
            return category
        }
        let settings = try reader.settings()
        let fallbackId = type == .expense ? settings?.ruleExpenseCategoryId : settings?.ruleIncomeCategoryId
        guard
            let category = CategoryRuleChoices.fallback(
                fallbackId, type: type, in: CategoryRuleChoices.usable(visible, hiddenIds: hidden))
        else { throw ShortcutError.noCategory }
        return category
    }
}
