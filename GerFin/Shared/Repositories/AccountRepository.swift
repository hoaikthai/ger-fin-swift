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
        var initialBalance: Decimal? = nil
        var description: String? = nil
        var isActive: Bool? = nil
        var icon: String? = nil
    }

    private let store: LocalStore
    private let writer: ChangeWriter
    private let settings: SettingsRepository
    private let makeId: () -> String

    init(store: LocalStore, writer: ChangeWriter, makeId: @escaping () -> String = TransactionRepository.newId) {
        self.store = store
        self.writer = writer
        self.settings = SettingsRepository(store: store, writer: writer)
        self.makeId = makeId
    }

    @discardableResult
    func create(name: String, currency: String, initialBalance: Decimal, description: String?, icon: String)
        throws -> AccountDTO
    {
        let row = AccountDTO(
            id: makeId(), name: name, currency: currency, balance: initialBalance,
            initialBalance: initialBalance, description: description, icon: icon)
        var body: [String: JSONValue] = [
            "name": .string(name),
            "currency": .string(currency),
            "balance": .money(initialBalance),
            "icon": .string(icon),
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
        let createIsUnsent = try hasUnsentCreate(id)
        var changes: [String: JSONValue] = [:]
        var activeChange: [String: JSONValue] = [:]
        if let initialBalance = edit.initialBalance {
            guard let stored = row.initialBalance else { throw RepositoryError.startingBalanceUnknown }
            if initialBalance != stored {
                row.initialBalance = initialBalance
                if createIsUnsent {
                    row.balance = initialBalance
                    changes["balance"] = .money(initialBalance)
                } else {
                    row.balance += initialBalance - stored
                    changes["initialBalance"] = .money(initialBalance)
                }
            }
        }
        if let name = edit.name, name != row.name {
            row.name = name
            changes["name"] = .string(name)
        }
        if let currency = edit.currency, currency != row.currency {
            row.currency = currency
            changes["currency"] = .string(currency)
        }
        if let description = edit.description, description != row.description {
            row.description = description
            changes["description"] = .string(description)
        }
        if let icon = edit.icon, icon != row.icon {
            row.icon = icon
            changes["icon"] = .string(icon)
        }
        if let isActive = edit.isActive, isActive != row.isActive {
            row.isActive = isActive
            if createIsUnsent {
                activeChange["isActive"] = .bool(isActive)
            } else {
                changes["isActive"] = .bool(isActive)
            }
        }
        if !changes.isEmpty { try writer.update(row, changes: .object(changes)) }
        if !activeChange.isEmpty { try writer.update(row, changes: .object(activeChange), mergesIntoCreate: false) }
    }

    private func hasUnsentCreate(_ id: String) throws -> Bool {
        guard let last = try store.changes(forRow: id).last else { return false }
        return last.isUnsent && last.changeKind == .create
    }

    func delete(_ id: String) throws {
        try writer.delete(.account, id: id)
        if try store.records(.userSettings).first?.decoded(UserSettingsDTO.self).defaultAccountId == id {
            try settings.setDefaultAccount(nil)
        }
    }
}
