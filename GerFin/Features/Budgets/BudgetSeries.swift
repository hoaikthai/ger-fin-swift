import Foundation

enum BudgetSeriesStatus: Equatable, Sendable {
    case current
    case renewing
    case ended
}

struct BudgetSeries: Identifiable, Equatable {
    var id: String { latest.seriesId }
    let latest: BudgetDTO
    let status: BudgetSeriesStatus

    func name(categoryNames: [String: String]) -> String {
        guard let categoryId = latest.categoryId else { return String(localized: "budgets.overall") }
        return categoryNames[categoryId] ?? String(localized: "dashboard.spending.uncategorized")
    }

    static func make(from budgets: [BudgetDTO], now: Date) -> [BudgetSeries] {
        let groups = Dictionary(grouping: budgets, by: \.seriesId)
        return groups.values.compactMap { rows -> BudgetSeries? in
            guard let latest = rows.max(by: { $0.periodStart < $1.periodStart }) else { return nil }
            return BudgetSeries(latest: latest, status: status(of: latest, now: now))
        }
    }

    private static func status(of budget: BudgetDTO, now: Date) -> BudgetSeriesStatus {
        guard budget.isActive else { return .ended }
        if now < DashboardFigures.periodEnd(of: budget) { return .current }
        return budget.isRepeating ? .renewing : .ended
    }
}
