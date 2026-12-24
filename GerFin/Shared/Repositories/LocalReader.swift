import Foundation

/// A transaction whose local change is not yet reflected in the pulled account balances.
struct PendingEffect: Equatable, Sendable {
    /// `nil` when the transaction was deleted locally.
    let current: TransactionDTO?
    /// The version already in the balances; `nil` for a transaction created on this device.
    let base: TransactionDTO?
}

enum RowSyncStatus: Equatable, Sendable {
    case pending, failed
}

struct FailedChange: Identifiable, Equatable, Sendable {
    /// The change's `seq`.
    let id: Int64
    let title: String
    let message: String
    let detail: String?
}

/// Read-only access to synced data for view models. Never returns `@Model` instances.
@MainActor
final class LocalReader {
    private let store: LocalStore

    init(store: LocalStore) {
        self.store = store
    }

    var revision: Int { store.revision }

    func all<Row: SyncDTO>(_ type: Row.Type) throws -> [Row] {
        try store.records(Row.entity).map { try $0.decoded(Row.self) }
    }

    func transactions(from start: Date, to end: Date) throws -> [TransactionDTO] {
        try store.transactionRecords(from: start, to: end).map { try $0.decoded(TransactionDTO.self) }
    }

    func latestTransactions(limit: Int) throws -> [TransactionDTO] {
        try store.latestTransactionRecords(limit: limit).map { try $0.decoded(TransactionDTO.self) }
    }

    func transaction(id: String) throws -> TransactionDTO? {
        guard let record = try store.record(.transaction, id: id), !record.deletedLocally else { return nil }
        return try record.decoded(TransactionDTO.self)
    }

    func transactionCount(accountId: String) throws -> Int {
        try all(TransactionDTO.self).count { $0.accountId == accountId }
    }

    func recurringCount(accountId: String) throws -> Int {
        try all(RecurringTransactionDTO.self).count { $0.accountId == accountId }
    }

    func categoryUsage(categoryId: String) throws -> CategoryUsage {
        CategoryUsage(
            transactions: try all(TransactionDTO.self).count { $0.categoryId == categoryId },
            recurring: try all(RecurringTransactionDTO.self).count { $0.categoryId == categoryId },
            budgets: try all(BudgetDTO.self).count { $0.categoryId == categoryId },
            children: try all(CategoryDTO.self).count { $0.parentId == categoryId }
        )
    }

    func hiddenCategoryIds() throws -> Set<String> {
        Set(try settings()?.hiddenCategoryIds ?? [])
    }

    func settings() throws -> UserSettingsDTO? {
        try all(UserSettingsDTO.self).first
    }

    func appCalendar(phone: Calendar = .autoupdatingCurrent) -> Calendar {
        AppCalendar.make(firstWeekday: (try? settings()?.firstWeekday) ?? 0, phone: phone)
    }

    func rates() throws -> [String: Double] {
        try store.rates()
    }

    func lastSyncedAt() throws -> Date? {
        try store.state().lastSyncedAt
    }

    func pendingEffects() throws -> [PendingEffect] {
        try store.records(.transaction, includeDeleted: true).filter(\.balancePending).map { record in
            PendingEffect(
                current: record.deletedLocally ? nil : try record.decoded(TransactionDTO.self),
                base: try record.balanceBase.map { try JSONCoding.makeDecoder().decode(TransactionDTO.self, from: $0) }
            )
        }
    }

    /// Sync state per row id; a failed change outranks a queued one.
    func rowStatuses() throws -> [String: RowSyncStatus] {
        var statuses: [String: RowSyncStatus] = [:]
        for change in try store.changes() {
            for id in change.rowIds where statuses[id] != .failed {
                statuses[id] = change.changeStatus == .failed ? .failed : .pending
            }
        }
        return statuses
    }

    func failedChanges() throws -> [FailedChange] {
        try store.changes(status: .failed).map { change in
            let title = try title(for: change)
            guard change.lastStatus != 0 else {
                return FailedChange(id: change.seq, title: title,
                                    message: change.lastError ?? String(localized: "errors.unexpected"), detail: nil)
            }
            let detail = change.lastError.flatMap { $0.isEmpty ? nil : $0 }
            return FailedChange(id: change.seq, title: title, message: APIError.message(forStatus: change.lastStatus),
                                detail: detail)
        }
    }

    private func title(for change: PendingChange) throws -> String {
        let entity = change.changeTarget.entity
        guard let record = try store.record(entity, id: change.rowId) else {
            return String(localized: "sync.item.unknown")
        }
        switch entity {
        case .transaction: return try record.decoded(TransactionDTO.self).description
        case .account: return try record.decoded(AccountDTO.self).name
        case .category: return try record.decoded(CategoryDTO.self).name
        case .recurringTransaction: return try record.decoded(RecurringTransactionDTO.self).description
        case .budget: return String(localized: "sync.item.budget")
        case .userSettings: return String(localized: "sync.item.settings")
        }
    }
}
