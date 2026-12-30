import Foundation

struct ReportSelection: Hashable, Sendable {
    let key: String
    let period: ReportPeriod
    let type: TransactionType
    let groupsSubcategories: Bool
    let trendSize: TrendSize
}
