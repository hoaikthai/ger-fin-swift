import Foundation

/// One page of `GET /sync/changes`.
struct SyncChanges: Decodable, Sendable {
    struct Rows: Decodable, Sendable {
        var accounts: [AccountDTO]
        var categories: [CategoryDTO]
        var transactions: [TransactionDTO]
        var budgets: [BudgetDTO]
        var recurringTransactions: [RecurringTransactionDTO]
        var userSettings: [UserSettingsDTO]
        var events: [EventDTO]
        var people: [PersonDTO]
        var debtEntries: [DebtEntryDTO]
        var categoryRules: [CategoryRuleDTO]

        private enum CodingKeys: String, CodingKey {
            case accounts, categories, transactions, budgets, recurringTransactions, userSettings, events, people,
                debtEntries, categoryRules
        }

        init(from decoder: any Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            accounts = try container.decode([AccountDTO].self, forKey: .accounts)
            categories = try container.decode([CategoryDTO].self, forKey: .categories)
            transactions = try container.decode([TransactionDTO].self, forKey: .transactions)
            budgets = try container.decode([BudgetDTO].self, forKey: .budgets)
            recurringTransactions = try container.decode([RecurringTransactionDTO].self, forKey: .recurringTransactions)
            userSettings = try container.decode([UserSettingsDTO].self, forKey: .userSettings)
            events = try container.decodeIfPresent([EventDTO].self, forKey: .events) ?? []
            people = try container.decodeIfPresent([PersonDTO].self, forKey: .people) ?? []
            debtEntries = try container.decodeIfPresent([DebtEntryDTO].self, forKey: .debtEntries) ?? []
            categoryRules = try container.decodeIfPresent([CategoryRuleDTO].self, forKey: .categoryRules) ?? []
        }
    }

    struct Deleted: Decodable, Equatable, Sendable {
        let entity: String
        let id: String
    }

    let changes: Rows
    let deleted: [Deleted]
    let cursor: Int64
    let hasMore: Bool

    func storedRows() throws -> [(SyncEntity, StoredRow)] {
        var rows: [(SyncEntity, StoredRow)] = []
        func add(_ dtos: [some SyncDTO]) throws {
            for dto in dtos { rows.append((type(of: dto).entity, try StoredRow(dto))) }
        }
        try add(changes.accounts)
        try add(changes.categories)
        try add(changes.categoryRules)
        try add(changes.transactions)
        try add(changes.budgets)
        try add(changes.recurringTransactions)
        try add(changes.userSettings)
        try add(changes.events)
        try add(changes.people)
        try add(changes.debtEntries)
        return rows
    }
}
