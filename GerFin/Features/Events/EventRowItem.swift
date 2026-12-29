import Foundation

struct EventRowItem: Identifiable, Equatable {
    let id: String
    let name: String
    let icon: String
    let dateRange: ClosedRange<Date>?
    let transactionCount: Int
    let spent: Decimal
    let currency: String
}
