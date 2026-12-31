import Foundation

/// Offline-first transaction edits: every call writes locally and queues the change.
@MainActor
final class TransactionRepository {
    /// Seeded default categories the server uses for transfers (must match `SeedDefaultCategories`).
    static let outgoingTransferCategory = "Outgoing transfer"
    static let incomingTransferCategory = "Incoming transfer"
    static let feeCategory = "Bills & Utilities"

    enum RepositoryError: Error, Equatable {
        case notFound
        case missingTransferCategories
        case missingFeeCategory
    }

    enum EventIdChange: Equatable {
        case set(String)
        case clear
    }

    struct Edit {
        var type: TransactionType? = nil
        var amount: Decimal? = nil
        var description: String? = nil
        var categoryId: String? = nil
        var accountId: String? = nil
        var date: Date? = nil
        var isExcludedFromReports: Bool? = nil
        var eventId: EventIdChange? = nil
    }

    private let store: LocalStore
    private let writer: ChangeWriter
    private let makeId: () -> String

    init(store: LocalStore, writer: ChangeWriter, makeId: @escaping () -> String = TransactionRepository.newId) {
        self.store = store
        self.writer = writer
        self.makeId = makeId
    }

    /// The API's `uuid` validator only accepts lowercase.
    nonisolated static func newId() -> String {
        UUID().uuidString.lowercased()
    }

    @discardableResult
    func create(
        type: TransactionType, amount: Decimal, description: String, categoryId: String,
        accountId: String, date: Date,
        isExcludedFromReports: Bool = false,
        eventId: String? = nil,
        recurringTransactionId: String? = nil
    ) throws -> TransactionDTO {
        let row = TransactionDTO(
            id: makeId(), type: type, amount: amount, description: description,
            categoryId: categoryId, accountId: accountId, transactionDate: date,
            recurringTransactionId: recurringTransactionId, isExcludedFromReports: isExcludedFromReports,
            eventId: eventId)
        try writer.create(row, body: Self.createBody(row))
        return row
    }

    private static func createBody(_ row: TransactionDTO) -> JSONValue {
        var body: [String: JSONValue] = [
            "type": .string(row.type.rawValue),
            "amount": .money(row.amount),
            "description": .string(row.description),
            "categoryId": .string(row.categoryId),
            "accountId": .string(row.accountId),
            "transactionDate": .date(row.transactionDate),
            "isExcludedFromReports": .bool(row.isExcludedFromReports),
        ]
        if let recurringTransactionId = row.recurringTransactionId {
            body["recurringTransactionId"] = .string(recurringTransactionId)
        }
        if let eventId = row.eventId { body["eventId"] = .string(eventId) }
        return .object(body)
    }

    func update(_ id: String, _ edit: Edit) throws {
        guard let record = try store.record(.transaction, id: id), !record.deletedLocally else {
            throw RepositoryError.notFound
        }
        var row = try record.decoded(TransactionDTO.self)
        let linkedEntry = try linkedEntry(of: id)
        if linkedEntry != nil,
            edit.type.map({ $0 != row.type }) == true || edit.categoryId.map({ $0 != row.categoryId }) == true
                || edit.isExcludedFromReports == false
        {
            throw DebtError.lockedField
        }
        var changes: [String: JSONValue] = [:]
        if let type = edit.type {
            row.type = type
            changes["type"] = .string(type.rawValue)
        }
        if let amount = edit.amount {
            row.amount = amount
            changes["amount"] = .money(amount)
        }
        if let description = edit.description {
            row.description = description
            changes["description"] = .string(description)
        }
        if let categoryId = edit.categoryId {
            row.categoryId = categoryId
            changes["categoryId"] = .string(categoryId)
        }
        if let accountId = edit.accountId {
            row.accountId = accountId
            changes["accountId"] = .string(accountId)
        }
        if let date = edit.date {
            row.transactionDate = date
            changes["transactionDate"] = .date(date)
        }
        if let isExcludedFromReports = edit.isExcludedFromReports {
            row.isExcludedFromReports = isExcludedFromReports
            changes["isExcludedFromReports"] = .bool(isExcludedFromReports)
        }
        var linksPendingEvent = false
        switch edit.eventId {
        case .set(let eventId):
            linksPendingEvent = try store.changes(forRow: eventId).contains {
                $0.changeTarget == .event && $0.changeKind == .create
            }
            row.eventId = eventId
            changes["eventId"] = .string(eventId)
            changes["clearEventId"] = .bool(false)
        case .clear:
            row.eventId = nil
            changes["eventId"] = .null
            changes["clearEventId"] = .bool(true)
        case nil:
            break
        }
        let linkedUpdate = try linkedEntry.flatMap { try entryUpdate(of: $0, to: row, edit: edit) }
        try writer.batch {
            try writer.update(
                row, changes: .object(changes), mergesIntoCreate: !linksPendingEvent,
                requeuesAtEnd: linksPendingEvent)
            if let linkedUpdate {
                try writer.update(
                    linkedUpdate.entry, changes: linkedUpdate.changes, mergesIntoCreate: !linksPendingEvent,
                    requeuesAtEnd: linksPendingEvent)
            }
        }
    }

    func delete(_ id: String) throws {
        let linkedEntry = try linkedEntry(of: id)
        try writer.batch {
            if let linkedEntry { try writer.delete(.debtEntry, id: linkedEntry.id) }
            try writer.delete(.transaction, id: id)
        }
    }

    private func linkedEntry(of transactionId: String) throws -> DebtEntryDTO? {
        try store.records(.debtEntry)
            .compactMap { try? $0.decoded(DebtEntryDTO.self) }
            .first { $0.transactionId == transactionId }
    }

    private func entryUpdate(
        of entry: DebtEntryDTO, to row: TransactionDTO, edit: Edit
    ) throws -> (entry: DebtEntryDTO, changes: JSONValue)? {
        guard edit.amount != nil || edit.accountId != nil || edit.date != nil || edit.description != nil else {
            return nil
        }
        var entry = entry
        if let account = try store.record(.account, id: row.accountId).flatMap({ try? $0.decoded(AccountDTO.self) }) {
            entry.currency = account.currency
        }
        var changes: [String: JSONValue] = ["currency": .string(entry.currency)]
        if edit.amount != nil {
            entry.amount = abs(row.amount)
            changes["amount"] = .money(entry.amount)
        }
        if edit.date != nil {
            entry.entryDate = row.transactionDate
            changes["entryDate"] = .date(entry.entryDate)
        }
        if edit.description != nil {
            entry.description = row.description
            changes["description"] = .string(entry.description)
        }
        if entry.kind == .collected || entry.kind == .repaid {
            let entries = try store.records(.debtEntry).compactMap { try? $0.decoded(DebtEntryDTO.self) }
            let open = DebtBalances.open(
                personId: entry.personId, currency: entry.currency, entries: entries, excluding: entry.id)
            let owed = max(Decimal(-entry.kind.sign) * open, 0)
            if entry.amount > owed { throw DebtError.exceedsBalance(owed) }
        }
        return (entry, .object(changes))
    }

    /// Two linked legs (source expense, destination income) sent as one `POST /transfers`.
    @discardableResult
    func transfer(
        from sourceAccountId: String, to destinationAccountId: String, amount: Decimal,
        destinationAmount: Decimal? = nil, description: String,
        date: Date, eventId: String? = nil, fee: Decimal? = nil
    ) throws -> (source: TransactionDTO, destination: TransactionDTO) {
        let categories = try store.records(.category).map { try $0.decoded(CategoryDTO.self) }
        guard let outgoing = categories.first(where: { $0.isDefault && $0.type == "expense" && $0.name == Self.outgoingTransferCategory }),
            let incoming = categories.first(where: { $0.isDefault && $0.type == "income" && $0.name == Self.incomingTransferCategory })
        else { throw RepositoryError.missingTransferCategories }
        let feeCategoryId = Self.feeCategoryId(in: categories)
        if fee != nil, feeCategoryId == nil { throw RepositoryError.missingFeeCategory }

        let sourceId = makeId()
        let destinationId = makeId()
        let magnitude = abs(amount)
        let source = TransactionDTO(
            id: sourceId, type: .expense, amount: -magnitude, description: description,
            categoryId: outgoing.id, accountId: sourceAccountId, transactionDate: date,
            relatedTransactionId: destinationId, eventId: eventId)
        let destination = TransactionDTO(
            id: destinationId, type: .income, amount: abs(destinationAmount ?? magnitude),
            description: description, categoryId: incoming.id,
            accountId: destinationAccountId, transactionDate: date,
            relatedTransactionId: sourceId, eventId: eventId)
        var body: [String: JSONValue] = [
            "sourceAccountId": .string(sourceAccountId),
            "destinationAccountId": .string(destinationAccountId),
            "amount": .money(magnitude),
            "description": .string(description),
            "transactionDate": .date(date),
        ]
        if let destinationAmount { body["destinationAmount"] = .money(abs(destinationAmount)) }
        if let eventId { body["eventId"] = .string(eventId) }
        let feeRow = fee.flatMap { fee in
            feeCategoryId.map { categoryId in
                TransactionDTO(
                    id: makeId(), type: .expense, amount: -abs(fee),
                    description: String(localized: "transactions.transferFee.description"),
                    categoryId: categoryId, accountId: sourceAccountId, transactionDate: date, eventId: eventId)
            }
        }
        try writer.createTransfer(
            source: source, destination: destination, body: .object(body),
            fee: feeRow.map { ($0, Self.createBody($0)) })
        return (source, destination)
    }

    func feeCategoryId() throws -> String? {
        Self.feeCategoryId(in: try store.records(.category).compactMap { try? $0.decoded(CategoryDTO.self) })
    }

    private static func feeCategoryId(in categories: [CategoryDTO]) -> String? {
        categories.first { $0.isDefault && $0.type == "expense" && $0.name == feeCategory }?.id
    }
}
