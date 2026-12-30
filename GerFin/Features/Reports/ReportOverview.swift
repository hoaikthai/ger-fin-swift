import Foundation

struct ReportOverview: Equatable, Sendable {
    let total: Decimal
    let before: Decimal
    let rows: [ReportCategoryRow]
    let slices: [ReportSlice]
    let trend: ReportTrend
    let movers: [ReportMover]
    let isApproximate: Bool

    var change: Double? {
        before == 0 ? nil : ((total - before) / before).doubleValue
    }
}
