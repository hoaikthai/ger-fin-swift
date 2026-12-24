import Foundation

struct BudgetProgress: Equatable, Sendable {
    let spent: Decimal
    let total: Decimal
    let left: Decimal
    let currency: String
    let daysLeft: Int
    let upcoming: Decimal
    let perDay: Decimal?
    let isOverBudget: Bool
    let isApproximate: Bool

    var spentFraction: Double {
        total > 0 ? min(max((spent / total).doubleValue, 0), 1) : 0
    }

    var isCommittedToRecurring: Bool { !isOverBudget && left > 0 && upcoming >= left }
}
