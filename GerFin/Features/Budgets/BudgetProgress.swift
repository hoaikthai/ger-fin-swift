import Foundation

struct BudgetProgress: Equatable, Sendable {
    let spent: Double
    let total: Double
    let left: Double
    let currency: String
    let daysLeft: Int
    let upcoming: Double
    let perDay: Double?
    let isOverBudget: Bool
    let isApproximate: Bool

    var isCommittedToRecurring: Bool { !isOverBudget && left > 0 && upcoming >= left }
}
