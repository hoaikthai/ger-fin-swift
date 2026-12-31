import Foundation
import os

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
    private static let logger = Logger(subsystem: "com.gerfin.app", category: "reader")

    private let store: LocalStore

    init(store: LocalStore) {
        self.store = store
    }

    var revision: Int { store.revision }

    func all<Row: SyncDTO>(_ type: Row.Type) throws -> [Row] {
        decodable(try store.records(Row.entity), as: Row.self)
    }

    func transactions(from start: Date, to end: Date) throws -> [TransactionDTO] {
        decodable(try store.transactionRecords(from: start, to: end), as: TransactionDTO.self)
    }

    func latestTransactions(limit: Int) throws -> [TransactionDTO] {
        decodable(try store.latestTransactionRecords(limit: limit), as: TransactionDTO.self)
    }

    func oldestTransactionDate() throws -> Date? {
        try store.oldestTransactionRecord()?.date
    }

    func events() throws -> [EventDTO] {
        decodable(try store.records(.event), as: EventDTO.self)
    }

    func people() throws -> [PersonDTO] {
        decodable(try store.records(.person), as: PersonDTO.self)
    }

    func categoryRules() throws -> [CategoryRuleDTO] {
        decodable(try store.records(.categoryRule), as: CategoryRuleDTO.self)
    }

    func debtEntries(personId: String? = nil) throws -> [DebtEntryDTO] {
        decodable(try store.records(.debtEntry), as: DebtEntryDTO.self)
            .filter { personId == nil || $0.personId == personId }
            .sorted { $0.entryDate > $1.entryDate }
    }

    func debtEntry(transactionId: String) throws -> DebtEntryDTO? {
        try debtEntries().first { $0.transactionId == transactionId }
    }

    func transactions(eventId: String) throws -> [TransactionDTO] {
        guard try store.transactionKeysReady() else {
            return decodable(try store.records(.transaction), as: TransactionDTO.self).filter { $0.eventId == eventId }
        }
        return decodable(try store.transactionRecords(eventId: eventId), as: TransactionDTO.self)
    }

    func liveEventId(of transaction: TransactionDTO, events: [EventDTO]) -> String? {
        guard let eventId = transaction.eventId, events.contains(where: { $0.id == eventId }) else { return nil }
        return eventId
    }

    private func decodable<Row: SyncDTO>(_ records: [EntityRecord], as type: Row.Type) -> [Row] {
        records.compactMap { record in
            do {
                return try record.decoded(Row.self)
            } catch {
                logUndecodable(record, error)
                return nil
            }
        }
    }

    private func strictAll<Row: SyncDTO>(_ type: Row.Type) throws -> [Row] {
        try store.records(Row.entity).map { try $0.decoded(Row.self) }
    }

    private func logUndecodable(_ record: EntityRecord, _ error: any Error) {
        Self.logger.error(
            "Skipping undecodable \(record.table, privacy: .public) row \(record.rowId, privacy: .public): \(String(describing: error))"
        )
    }

    func transaction(id: String) throws -> TransactionDTO? {
        guard let record = try store.record(.transaction, id: id), !record.deletedLocally else { return nil }
        return try record.decoded(TransactionDTO.self)
    }

    func transactionCount(accountId: String) throws -> Int {
        guard try store.transactionKeysReady() else {
            return try strictAll(TransactionDTO.self).count { $0.accountId == accountId }
        }
        return try store.transactionCount(accountId: accountId)
    }

    func recurringCount(accountId: String) throws -> Int {
        try strictAll(RecurringTransactionDTO.self).count { $0.accountId == accountId }
    }

    func categoryUsage(categoryId: String) throws -> CategoryUsage {
        CategoryUsage(
            transactions: try categoryTransactionCount(categoryId),
            recurring: try strictAll(RecurringTransactionDTO.self).count { $0.categoryId == categoryId },
            budgets: try strictAll(BudgetDTO.self).count { $0.categoryId == categoryId },
            children: try strictAll(CategoryDTO.self).count { $0.parentId == categoryId }
        )
    }

    private func categoryTransactionCount(_ categoryId: String) throws -> Int {
        guard try store.transactionKeysReady() else {
            return try strictAll(TransactionDTO.self).count { $0.categoryId == categoryId }
        }
        return try store.transactionCount(categoryId: categoryId)
    }

    func hiddenCategoryIds() throws -> Set<String> {
        Set(try settings()?.hiddenCategoryIds ?? [])
    }

    func settings() throws -> UserSettingsDTO? {
        try strictAll(UserSettingsDTO.self).first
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
        try store.balancePendingRecords().compactMap { record in
            do {
                return PendingEffect(
                    current: record.deletedLocally ? nil : try record.decoded(TransactionDTO.self),
                    base: try record.balanceBase.map { try JSONCoding.decoder.decode(TransactionDTO.self, from: $0) }
                )
            } catch {
                logUndecodable(record, error)
                return nil
            }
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
                return FailedChange(
                    id: change.seq, title: title,
                    message: change.lastError ?? String(localized: "errors.unexpected"), detail: nil)
            }
            let detail = change.lastError.flatMap { $0.isEmpty ? nil : $0 }
            return FailedChange(
                id: change.seq, title: title, message: APIError.message(forStatus: change.lastStatus),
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
        case .event: return try record.decoded(EventDTO.self).name
        case .person: return try record.decoded(PersonDTO.self).name
        case .categoryRule: return try record.decoded(CategoryRuleDTO.self).keyword
        case .debtEntry: return try debtEntryTitle(try record.decoded(DebtEntryDTO.self))
        }
    }

    private func debtEntryTitle(_ entry: DebtEntryDTO) throws -> String {
        guard entry.description.isEmpty else { return entry.description }
        let name = try store.record(.person, id: entry.personId).flatMap { try? $0.decoded(PersonDTO.self).name }
        return DebtRepository.defaultDescription(kind: entry.kind, personName: name ?? "")
    }
}
