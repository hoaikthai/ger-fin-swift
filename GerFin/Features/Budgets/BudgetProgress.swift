import Foundation

struct BudgetProgress: Equatable, Sendable {
    let spent: Double
    let total: Double
    let left: Double
    let currency: String
    let daysLeft: Int
    let perDay: Double?
    let isOverBudget: Bool
    let isApproximate: Bool
}
