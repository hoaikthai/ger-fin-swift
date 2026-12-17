import Foundation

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
