import Foundation

struct NewRecurring: Equatable {
    var type: TransactionType
    var amount: Decimal
    var description: String
    var categoryId: String
    var accountId: String
    var frequency: RecurrenceFrequency
    var startDate: Date
    var endDate: Date?
    var isExcludedFromReports = false
}

@MainActor
final class RecurringRepository {
    enum RepositoryError: Error, Equatable {
        case notFound
        case ended
    }

    enum EndDateChange: Equatable {
        case set(Date)
        case clear
    }

    struct Edit {
        var amount: Decimal? = nil
        var description: String? = nil
        var categoryId: String? = nil
        var accountId: String? = nil
        var frequency: RecurrenceFrequency? = nil
        var endDate: EndDateChange? = nil
        var isExcludedFromReports: Bool? = nil
    }

    private let store: LocalStore
    private let writer: ChangeWriter
    private let makeId: () -> String

    init(store: LocalStore, writer: ChangeWriter, makeId: @escaping () -> String = TransactionRepository.newId) {
        self.store = store
        self.writer = writer
        self.makeId = makeId
    }

    @discardableResult
    func create(_ new: NewRecurring, today: Date) throws -> RecurringTransactionDTO {
        let nextDue = RecurrenceSchedule.firstDue(start: new.startDate, today: today, frequency: new.frequency)
        let row = RecurringTransactionDTO(
            id: makeId(), type: new.type, amount: new.amount,
            description: new.description, categoryId: new.categoryId,
            accountId: new.accountId, frequency: new.frequency.rawValue,
            startDate: new.startDate, endDate: new.endDate, nextDueDate: nextDue,
            isExcludedFromReports: new.isExcludedFromReports)
        var body: [String: JSONValue] = [
            "type": .string(new.type.rawValue),
            "amount": .money(new.amount),
            "description": .string(new.description),
            "categoryId": .string(new.categoryId),
            "accountId": .string(new.accountId),
            "frequency": .string(new.frequency.rawValue),
            "startDate": .date(new.startDate),
            "nextDueDate": .date(nextDue),
            "isExcludedFromReports": .bool(new.isExcludedFromReports),
        ]
        if let endDate = new.endDate { body["endDate"] = .date(endDate) }
        try writer.create(row, body: .object(body))
        return row
    }

    func update(_ id: String, _ edit: Edit) throws {
        var row = try liveRow(id)
        var changes: [String: JSONValue] = [:]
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
        if let frequency = edit.frequency {
            row.frequency = frequency.rawValue
            if let nextDue = row.nextDueDate {
                row.nextDueDate = RecurrenceSchedule.firstOccurrence(
                    onOrAfter: nextDue, start: row.startDate,
                    frequency: frequency)
            }
            changes["frequency"] = .string(frequency.rawValue)
        }
        if let isExcludedFromReports = edit.isExcludedFromReports {
            row.isExcludedFromReports = isExcludedFromReports
            changes["isExcludedFromReports"] = .bool(isExcludedFromReports)
        }
        switch edit.endDate {
        case .set(let date):
            row.endDate = date
            changes["endDate"] = .date(date)
            changes["clearEndDate"] = .bool(false)
        case .clear:
            row.endDate = nil
            changes["endDate"] = .null
            changes["clearEndDate"] = .bool(true)
        case nil:
            break
        }
        if !changes.isEmpty { try writer.update(row, changes: .object(changes), mergesIntoCreate: false) }
    }

    func setActive(_ id: String, _ isActive: Bool, today: Date) throws {
        var row = try liveRow(id)
        guard row.isActive != isActive else { return }
        if isActive, let frequency = RecurrenceFrequency(rawValue: row.frequency) {
            let from = row.nextDueDate.map { Self.utcDay($0) > Self.utcDay(today) ? $0 : today } ?? today
            let nextDue = RecurrenceSchedule.firstOccurrence(onOrAfter: from, start: row.startDate, frequency: frequency)
            if let endDate = row.endDate, Self.utcDay(nextDue) > Self.utcDay(endDate) {
                throw RepositoryError.ended
            }
            row.nextDueDate = nextDue
        }
        row.isActive = isActive
        try writer.update(row, changes: .object(["isActive": .bool(isActive)]), mergesIntoCreate: false)
    }

    func delete(_ id: String) throws {
        let templateIsUnsent = try store.changes(forRow: id).contains { $0.changeKind == .create && $0.isUnsent }
        for record in try store.records(.transaction) where templateIsUnsent && !record.deletedLocally {
            var transaction = try record.decoded(TransactionDTO.self)
            guard transaction.recurringTransactionId == id,
                try store.changes(forRow: transaction.id).contains(where: { $0.changeKind == .create && $0.isUnsent })
            else { continue }
            transaction.recurringTransactionId = nil
            try writer.update(transaction, changes: .object(["recurringTransactionId": .null]))
        }
        try writer.delete(.recurringTransaction, id: id)
    }

    private func liveRow(_ id: String) throws -> RecurringTransactionDTO {
        guard let record = try store.record(.recurringTransaction, id: id), !record.deletedLocally else {
            throw RepositoryError.notFound
        }
        return try record.decoded(RecurringTransactionDTO.self)
    }

    private static func utcDay(_ date: Date) -> Date {
        BudgetPeriod.utc.startOfDay(for: date)
    }
}
