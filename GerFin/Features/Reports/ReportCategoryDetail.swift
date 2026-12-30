import Foundation

struct ReportCategoryDetail: Equatable, Sendable {
    let row: ReportCategoryRow
    let count: Int
    let subcategories: [ReportCategoryRow]
    let trend: ReportTrend
    let largest: [TransactionDTO]
    let all: [TransactionDTO]
}
