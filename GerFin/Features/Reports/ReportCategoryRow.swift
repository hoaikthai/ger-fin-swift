import Foundation

struct ReportCategoryRow: Identifiable, Equatable, Sendable {
    let id: String
    let name: String
    let icon: String?
    let total: Decimal
    let share: Double
    let change: Double?
    let before: Decimal
}
