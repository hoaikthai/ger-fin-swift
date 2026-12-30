import Foundation
import SwiftData

/// One row of any synced table (see `SyncEntity`), stored as the entity's wire JSON.
@Model
final class EntityRecord {
    #Unique<EntityRecord>([\.table, \.rowId])
    #Index<EntityRecord>(
        [\.table], [\.table, \.date], [\.table, \.accountId], [\.table, \.categoryId], [\.table, \.eventId],
        [\.table, \.keysVersion])

    static let keysFilled = 1
    static let keysFailed = -1

    /// `SyncEntity` raw value.
    var table: String
    var rowId: String
    /// Current local version (may include unsynced edits).
    private(set) var json: Data
    /// Last server-confirmed version; `nil` if the server has never confirmed this row.
    var serverJSON: Data?
    /// `transactionDate` for transactions, `.distantPast` otherwise.
    var date: Date
    /// Deleted on this device, awaiting server confirmation; hidden from every read.
    var deletedLocally: Bool
    /// Transactions only: a local change not yet reflected in the pulled account balances.
    var balancePending: Bool
    /// The version reflected in the pulled balances when `balancePending` was set (`nil` for a new row).
    var balanceBase: Data?
    /// When the server last confirmed a push of this row.
    var confirmedAt: Date?
    var accountId: String?
    var categoryId: String?
    var eventId: String?
    var keysVersion: Int = 0

    init(table: SyncEntity, stored: StoredRow, confirmed: Bool) {
        self.table = table.rawValue
        rowId = stored.id
        json = stored.json
        serverJSON = confirmed ? stored.json : nil
        date = stored.date
        deletedLocally = false
        balancePending = false
        balanceBase = nil
        confirmedAt = nil
        setKeys(stored.keys)
    }

    var entity: SyncEntity { SyncEntity(rawValue: table) ?? .transaction }

    func apply(_ row: StoredRow) {
        json = row.json
        date = row.date
        setKeys(row.keys)
    }

    func replaceJSON(_ data: Data) {
        json = data
        keysVersion = 0
    }

    func fillKeys() {
        guard table == SyncEntity.transaction.rawValue else { return setKeys(nil) }
        setKeys(try? decoded(TransactionDTO.self).recordKeys)
    }

    private func setKeys(_ keys: RecordKeys?) {
        let required = table == SyncEntity.transaction.rawValue
        accountId = keys?.accountId
        categoryId = keys?.categoryId
        eventId = keys?.eventId
        keysVersion = required && keys == nil ? Self.keysFailed : Self.keysFilled
    }

    /// Records the pre-change version once; later edits keep the first base.
    func markBalancePending(base: Data?) {
        guard !balancePending else { return }
        balancePending = true
        balanceBase = base
    }

    func decoded<Row: SyncDTO>(_ type: Row.Type) throws -> Row {
        try JSONCoding.decoder.decode(Row.self, from: json)
    }
}
