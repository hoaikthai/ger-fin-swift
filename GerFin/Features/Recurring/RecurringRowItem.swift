import Foundation

enum RecurringStatus: Equatable {
    case next(Date)
    case paused
    case ended(Date?)
}

struct RecurringRowItem: Identifiable, Equatable {
    let id: String
    let description: String
    let amount: Decimal
    let currency: String
    let frequency: RecurrenceFrequency?
    let status: RecurringStatus
    let syncStatus: RowSyncStatus?
}

enum RecurringSectionKind: CaseIterable {
    case active, ended
}

struct RecurringSection: Identifiable {
    var id: RecurringSectionKind { kind }
    let kind: RecurringSectionKind
    let rows: [RecurringRowItem]
}
