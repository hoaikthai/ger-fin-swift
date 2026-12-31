import Foundation

enum PersonChoice: Equatable {
    case existing(String)
    case new(String)
}

enum Settlement: Equatable {
    case account(String)
    case currency(String)
}

@MainActor
final class DebtRepository {
    private let store: LocalStore
    private let writer: ChangeWriter
    private let transactions: TransactionRepository
    private let makeId: () -> String

    init(
        store: LocalStore, writer: ChangeWriter, transactions: TransactionRepository,
        makeId: @escaping () -> String = TransactionRepository.newId
    ) {
        self.store = store
        self.writer = writer
        self.transactions = transactions
        self.makeId = makeId
    }

    static func defaultDescription(kind: DebtKind, personName: String) -> String {
        switch kind {
        case .lent: String(localized: "debts.description.lent \(personName)")
        case .borrowed: String(localized: "debts.description.borrowed \(personName)")
        case .collected: String(localized: "debts.description.collected \(personName)")
        case .repaid: String(localized: "debts.description.repaid \(personName)")
        }
    }

    @discardableResult
    func create(
        kind: DebtKind, amount: Decimal, person: PersonChoice, settlement: Settlement, date: Date,
        description: String
    ) throws -> DebtEntryDTO {
        let text = description.trimmingCharacters(in: .whitespacesAndNewlines)
        let magnitude = abs(amount)
        return try writer.batch {
            let owner = try resolve(person)
            var currency: String
            var transactionId: String?
            switch settlement {
            case .account(let accountId):
                let categories = try store.records(.category).compactMap { try? $0.decoded(CategoryDTO.self) }
                guard let category = CategoryDTO.debtCategory(for: kind, in: categories) else {
                    throw DebtError.missingDebtCategory
                }
                let account = try liveRow(.account, id: accountId, as: AccountDTO.self)
                currency = account.currency
                let transaction = try transactions.create(
                    type: kind.transactionType,
                    amount: kind.transactionType == .expense ? -magnitude : magnitude,
                    description: text.isEmpty ? Self.defaultDescription(kind: kind, personName: owner.name) : text,
                    categoryId: category.id, accountId: accountId, date: date, isExcludedFromReports: true)
                transactionId = transaction.id
            case .currency(let code):
                currency = code
            }
            let entry = DebtEntryDTO(
                id: makeId(), personId: owner.id, kind: kind, amount: magnitude, currency: currency,
                entryDate: date, description: text, transactionId: transactionId)
            var body: [String: JSONValue] = [
                "personId": .string(entry.personId),
                "kind": .string(entry.kind.rawValue),
                "amount": .money(entry.amount),
                "currency": .string(entry.currency),
                "entryDate": .date(entry.entryDate),
                "description": .string(entry.description),
            ]
            if let transactionId { body["transactionId"] = .string(transactionId) }
            try writer.create(entry, body: .object(body))
            return entry
        }
    }

    @discardableResult
    func recordRepayment(
        personId: String, currency: String, amount: Decimal, accountId: String, date: Date, description: String
    ) throws -> DebtEntryDTO {
        guard try liveRow(.account, id: accountId, as: AccountDTO.self).currency == currency else {
            throw DebtError.currencyMismatch
        }
        let open = try openBalance(personId: personId, currency: currency)
        guard open != 0 else { throw DebtError.nothingOwed }
        guard abs(amount) <= abs(open) else { throw DebtError.exceedsBalance(abs(open)) }
        return try create(
            kind: open > 0 ? .collected : .repaid, amount: amount, person: .existing(personId),
            settlement: .account(accountId), date: date, description: description)
    }

    func delete(entryId: String) throws {
        let entry = try liveRow(.debtEntry, id: entryId, as: DebtEntryDTO.self)
        try writer.batch {
            try writer.delete(.debtEntry, id: entry.id)
            if let transactionId = entry.transactionId { try transactions.delete(transactionId) }
        }
    }

    func openBalance(personId: String, currency: String, excluding entryId: String? = nil) throws -> Decimal {
        let entries = try store.records(.debtEntry).compactMap { try? $0.decoded(DebtEntryDTO.self) }
        return DebtBalances.open(personId: personId, currency: currency, entries: entries, excluding: entryId)
    }

    private func resolve(_ choice: PersonChoice) throws -> PersonDTO {
        switch choice {
        case .existing(let id):
            return try liveRow(.person, id: id, as: PersonDTO.self)
        case .new(let name):
            let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
            let people = try store.records(.person).compactMap { try? $0.decoded(PersonDTO.self) }
            if let match = people.first(where: {
                $0.name.trimmingCharacters(in: .whitespacesAndNewlines).caseInsensitiveCompare(trimmed) == .orderedSame
            }) {
                return match
            }
            let person = PersonDTO(id: makeId(), name: trimmed)
            try writer.create(person, body: .object(["name": .string(trimmed)]))
            return person
        }
    }

    private func liveRow<Row: SyncDTO>(_ table: SyncEntity, id: String, as type: Row.Type) throws -> Row {
        guard let record = try store.record(table, id: id), !record.deletedLocally else {
            throw DebtError.notFound
        }
        return try record.decoded(Row.self)
    }
}
