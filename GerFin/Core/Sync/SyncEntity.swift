import Foundation

/// The tables mirrored from the API. Raw values match `deleted[].entity` in `GET /sync/changes`.
enum SyncEntity: String, CaseIterable, Codable, Sendable {
    case account, category, transaction, budget, recurringTransaction, userSettings, event

    /// REST collection used to push changes.
    var path: String {
        switch self {
        case .account: "accounts"
        case .category: "categories"
        case .transaction: "transactions"
        case .budget: "budgets"
        case .recurringTransaction: "recurring-transactions"
        case .userSettings: "users/settings"
        case .event: "events"
        }
    }

    var dtoType: any SyncDTO.Type {
        switch self {
        case .account: AccountDTO.self
        case .category: CategoryDTO.self
        case .transaction: TransactionDTO.self
        case .budget: BudgetDTO.self
        case .recurringTransaction: RecurringTransactionDTO.self
        case .userSettings: UserSettingsDTO.self
        case .event: EventDTO.self
        }
    }

    /// Decodes a row (a feed row or a push reply, which may carry extra fields) and re-encodes it canonically.
    func storedRow(from value: JSONValue) throws -> StoredRow {
        try Self.storedRow(from: value, as: dtoType)
    }

    private static func storedRow<Row: SyncDTO>(from value: JSONValue, as _: Row.Type) throws -> StoredRow {
        try StoredRow(value.decoded(as: Row.self))
    }
}

/// What a pending change is sent to: one entity, or a transfer (two transaction legs in one request).
enum ChangeTarget: String, Codable, Sendable {
    case account, category, transaction, budget, recurringTransaction, userSettings, event, transfer

    init(_ entity: SyncEntity) {
        switch entity {
        case .account: self = .account
        case .category: self = .category
        case .transaction: self = .transaction
        case .budget: self = .budget
        case .recurringTransaction: self = .recurringTransaction
        case .userSettings: self = .userSettings
        case .event: self = .event
        }
    }

    var entity: SyncEntity {
        switch self {
        case .account: .account
        case .category: .category
        case .transaction, .transfer: .transaction
        case .budget: .budget
        case .recurringTransaction: .recurringTransaction
        case .userSettings: .userSettings
        case .event: .event
        }
    }
}
