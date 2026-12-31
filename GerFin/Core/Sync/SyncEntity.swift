import Foundation

/// The tables mirrored from the API. Raw values match `deleted[].entity` in `GET /sync/changes`.
enum SyncEntity: String, CaseIterable, Codable, Sendable {
    case account, category, transaction, budget, recurringTransaction, userSettings, event, person, debtEntry, categoryRule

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
        case .person: "people"
        case .debtEntry: "debt-entries"
        case .categoryRule: "category-rules"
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
        case .person: PersonDTO.self
        case .debtEntry: DebtEntryDTO.self
        case .categoryRule: CategoryRuleDTO.self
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
    case account, category, transaction, budget, recurringTransaction, userSettings, event, person, debtEntry, categoryRule, transfer

    init(_ entity: SyncEntity) {
        switch entity {
        case .account: self = .account
        case .category: self = .category
        case .transaction: self = .transaction
        case .budget: self = .budget
        case .recurringTransaction: self = .recurringTransaction
        case .userSettings: self = .userSettings
        case .event: self = .event
        case .person: self = .person
        case .debtEntry: self = .debtEntry
        case .categoryRule: self = .categoryRule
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
        case .person: .person
        case .debtEntry: .debtEntry
        case .categoryRule: .categoryRule
        }
    }
}
