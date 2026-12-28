import Foundation

struct DaySection: Identifiable, Equatable {
    let id: Date
    let items: [TransactionItem]

    static func group(_ items: [TransactionItem], calendar: Calendar) -> [DaySection] {
        let grouped = Dictionary(grouping: items) { calendar.startOfDay(for: $0.date) }
        return grouped.keys.sorted(by: >).map { DaySection(id: $0, items: grouped[$0] ?? []) }
    }
}
