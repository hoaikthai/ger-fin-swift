import Foundation

@MainActor
final class AccountRepository {
    enum RepositoryError: Error, Equatable {
        case notFound
        case startingBalanceUnknown
    }

    struct Edit {
        var name: String? = nil
        var currency: String? = nil
        var initialBalance: Double? = nil
        var description: String? = nil
        var isActive: Bool? = nil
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
    func create(name: String, currency: String, initialBalance: Double, description: String?) throws -> AccountDTO {
        let row = AccountDTO(id: makeId(), name: name, currency: currency, balance: initialBalance,
                             initialBalance: initialBalance, description: description)
        var body: [String: JSONValue] = [
            "name": .string(name),
            "currency": .string(currency),
            "balance": .number(initialBalance),
        ]
        if let description { body["description"] = .string(description) }
        try writer.create(row, body: .object(body))
        return row
    }

    func update(_ id: String, _ edit: Edit) throws {
        guard let record = try store.record(.account, id: id), !record.deletedLocally else {
            throw RepositoryError.notFound
        }
        var row = try record.decoded(AccountDTO.self)
        var changes: [String: JSONValue] = [:]
        if let initialBalance = edit.initialBalance {
            guard let stored = row.initialBalance else { throw RepositoryError.startingBalanceUnknown }
            if initialBalance != stored {
                row.balance += initialBalance - stored
                row.initialBalance = initialBalance
                changes["initialBalance"] = .number(initialBalance)
            }
        }
        if let name = edit.name, name != row.name { row.name = name; changes["name"] = .string(name) }
        if let currency = edit.currency, currency != row.currency { row.currency = currency; changes["currency"] = .string(currency) }
        if let description = edit.description, description != row.description {
            row.description = description
            changes["description"] = .string(description)
        }
        if let isActive = edit.isActive, isActive != row.isActive { row.isActive = isActive; changes["isActive"] = .bool(isActive) }
        guard !changes.isEmpty else { return }
        try writer.update(row, changes: .object(changes))
    }

    func delete(_ id: String) throws {
        try writer.delete(.account, id: id)
    }
}
