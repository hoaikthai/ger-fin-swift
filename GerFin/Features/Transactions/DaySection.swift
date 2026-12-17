import Foundation

struct DaySection: Identifiable, Equatable {
    let id: Date
    let items: [TransactionItem]
}
