import Foundation

/// A row of the recent-transactions card.
struct TransactionItem: Identifiable, Equatable, Sendable {
    let id: String
    let type: TransactionType
    /// Signed, in `currency` (the account's).
    let amount: Double
    let description: String
    let categoryName: String?
    let currency: String
    let date: Date
    let status: RowSyncStatus?

    var isIncome: Bool { type == .income }

    static let placeholder = TransactionItem(id: "placeholder", type: .expense, amount: -100_000,
                                             description: "Placeholder transaction", categoryName: "Category",
                                             currency: "VND", date: .now, status: nil)
}

struct DashboardContent: Equatable {
    let baseCurrency: String
    let netWorth: Figure
    let cashFlow: CashFlowFigure
    let budgetLeft: BudgetLeftFigure?
    let recent: [TransactionItem]
    let insights: SpendingInsights
    /// Rows with queued changes (shown as "includes N pending").
    let pendingCount: Int
}

enum DashboardState: Equatable {
    /// Signed in, waiting for the first sync.
    case settingUp
    /// Nothing synced yet and no connection.
    case unavailableOffline
    case ready(DashboardContent)
}
