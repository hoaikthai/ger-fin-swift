import Foundation

struct NewBudget: Equatable {
    var categoryId: String?
    var periodType: BudgetPeriodType
    var amount: Decimal
    var rollover: Bool
    var isRepeating: Bool
    var periodEnd: Date?
}

@MainActor
final class BudgetRepository {
    enum RepositoryError: Error, Equatable {
        case notFound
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
    func create(_ new: NewBudget, currency: String, now: Date = .now) throws -> BudgetDTO {
        let bounds = BudgetPeriod.bounds(new.periodType, now: now, customEnd: new.periodEnd)
        let isCustom = new.periodType == .custom
        let row = BudgetDTO(
            id: makeId(), seriesId: makeId().lowercased(), categoryId: new.categoryId,
            periodType: new.periodType.rawValue, periodStart: bounds.start, periodEnd: bounds.end,
            amount: new.amount, currency: currency, rollover: isCustom ? false : new.rollover,
            isRepeating: isCustom ? false : new.isRepeating)
        var body: [String: JSONValue] = ["periodType": .string(new.periodType.rawValue), "amount": .money(new.amount)]
        if let categoryId = new.categoryId { body["categoryId"] = .string(categoryId) }
        if isCustom {
            body["periodEnd"] = .string(BudgetPeriod.wireDate(bounds.end))
        } else {
            body["rollover"] = .bool(new.rollover)
            body["isRepeating"] = .bool(new.isRepeating)
        }
        try writer.create(row, body: .object(body))
        return row
    }

    func update(_ id: String, amount: Decimal?, rollover: Bool?, isRepeating: Bool?) throws {
        guard let record = try store.record(.budget, id: id), !record.deletedLocally else {
            throw RepositoryError.notFound
        }
        var row = try record.decoded(BudgetDTO.self)
        var changes: [String: JSONValue] = [:]
        if let amount, amount != row.amount {
            row.amount = amount
            changes["amount"] = .money(amount)
        }
        if let rollover, rollover != row.rollover {
            row.rollover = rollover
            changes["rollover"] = .bool(rollover)
        }
        if let isRepeating, isRepeating != row.isRepeating {
            row.isRepeating = isRepeating
            changes["isRepeating"] = .bool(isRepeating)
        }
        if !changes.isEmpty { try writer.update(row, changes: .object(changes)) }
    }

    func delete(seriesId: String) throws {
        for record in try store.records(.budget) where !record.deletedLocally {
            if try record.decoded(BudgetDTO.self).seriesId == seriesId {
                try writer.delete(.budget, id: record.rowId)
            }
        }
    }
}
