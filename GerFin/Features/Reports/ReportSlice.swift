import Foundation

struct ReportSlice: Identifiable, Equatable, Sendable {
    let id: String
    let name: String
    let total: Decimal
    let rank: Int
}
