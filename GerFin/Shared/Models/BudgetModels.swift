import Foundation

struct Budget: Decodable, Equatable, Sendable, Identifiable {
    let id: String
    let categoryId: String?
    let periodType: String
    let isActive: Bool

    /// The total-expense cap for the month (no category).
    var isOverallMonthly: Bool { categoryId == nil && periodType == "monthly" && isActive }
}

struct BudgetProgress: Decodable, Equatable, Sendable {
    let remaining: Double
}

struct BudgetDetail: Decodable, Equatable, Sendable {
    let currency: String
    let progress: BudgetProgress
}
