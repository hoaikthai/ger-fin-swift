import Foundation

struct ReportBar: Identifiable, Equatable, Sendable {
    let id: Date
    let range: Range<Date>
    let total: Decimal
    let isHighlighted: Bool
}

struct ReportTrend: Equatable, Sendable {
    let unit: BucketUnit
    let bars: [ReportBar]
    let previousYear: [Decimal]?
    let average: Decimal?
    let highest: ReportBar?
}
