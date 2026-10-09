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
        try add(changes.transactions)
        try add(changes.budgets)
        try add(changes.recurringTransactions)
        try add(changes.userSettings)
        return rows
    }
}
