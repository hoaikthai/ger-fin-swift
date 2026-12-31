import Foundation
import SwiftData

enum ChangeWriterError: Error, Equatable {
    case notFound
}

/// Applies a local edit and queues it for the server in one save (design §5). Merges only
/// into changes that were never sent: the engine bumps `attempts` before sending, and a
/// replayed create ignores a new payload, so merging into a sent change would lose the edit.
@MainActor
final class ChangeWriter {
    private let store: LocalStore
    private let now: () -> Date
    /// Called after every successful write (the app schedules a sync).
    var onWrite: () -> Void = {}
    private var batchDepth = 0

    init(store: LocalStore, now: @escaping () -> Date = Date.init) {
        self.store = store
        self.now = now
    }

    func create<Row: SyncDTO>(_ row: Row, body: JSONValue) throws {
        try write {
            try insertCreate(row, body: body)
        }
    }

    private func insertCreate<Row: SyncDTO>(_ row: Row, body: JSONValue) throws {
        let stamp = now()
        var row = row
        row.clientModifiedAt = stamp
        let record = EntityRecord(table: Row.entity, stored: try StoredRow(row), confirmed: false)
        if Row.entity == .transaction { record.markBalancePending(base: nil) }
        store.context.insert(record)
        try enqueue(
            ChangeTarget(Row.entity), rowId: row.id, kind: .create,
            payload: body.merging(.object(["id": .string(row.id), "clientModifiedAt": .date(stamp)])))
    }

    func update<Row: SyncDTO>(
        _ row: Row, changes: JSONValue, mergesIntoCreate: Bool = true,
        requeuesAtEnd: Bool = false
    ) throws {
        guard let record = try store.record(Row.entity, id: row.id), !record.deletedLocally else {
            throw ChangeWriterError.notFound
        }
        try write {
            let stamp = now()
            var row = row
            row.clientModifiedAt = stamp
            if Row.entity == .transaction { record.markBalancePending(base: record.json) }
            record.apply(try StoredRow(row))

            let body = changes.merging(.object(["clientModifiedAt": .date(stamp)]))
            let target = ChangeTarget(Row.entity)
            if let open = try store.changes(forRow: row.id).last,
                open.isUnsent, open.changeKind != .delete, mergesIntoCreate || open.changeKind != .create,
                open.changeTarget == target, open.rowId == row.id
            {
                let merged = try open.payloadValue().merging(body)
                if requeuesAtEnd && open.changeKind == .update {
                    store.context.delete(open)
                    try enqueue(target, rowId: row.id, kind: .update, payload: merged)
                } else {
                    try open.setPayload(merged)
                }
            } else {
                try enqueue(target, rowId: row.id, kind: .update, payload: body)
            }
        }
    }

    func delete(_ table: SyncEntity, id: String) throws {
        guard let record = try store.record(table, id: id), !record.deletedLocally else { return }
        try write {
            var legs = [record]
            if table == .transaction, let relatedId = try record.decoded(TransactionDTO.self).relatedTransactionId,
                let twin = try store.record(.transaction, id: relatedId)
            {
                legs.append(twin)
            }
            let changes = try uniqueChanges(forRows: legs.map(\.rowId))

            if let create = changes.first(where: { $0.changeKind == .create }), create.isUnsent {
                // The server never saw this row: forget it entirely.
                for change in changes { store.context.delete(change) }
                for leg in legs { store.context.delete(leg) }
            } else {
                for change in changes where change.isUnsent && change.changeKind == .update {
                    store.context.delete(change)
                }
                for leg in legs {
                    if table == .transaction { leg.markBalancePending(base: leg.json) }
                    leg.deletedLocally = true
                }
                try enqueue(ChangeTarget(table), rowId: id, kind: .delete, payload: .object([:]))
            }
        }
    }

    func createTransfer(
        source: TransactionDTO, destination: TransactionDTO, body: JSONValue,
        fee: (row: TransactionDTO, body: JSONValue)? = nil
    ) throws {
        try write {
            let stamp = now()
            for var leg in [source, destination] {
                leg.clientModifiedAt = stamp
                let record = EntityRecord(table: .transaction, stored: try StoredRow(leg), confirmed: false)
                record.markBalancePending(base: nil)
                store.context.insert(record)
            }
            try enqueue(
                .transfer, rowId: source.id, kind: .create,
                payload: body.merging(
                    .object([
                        "id": .string(source.id),
                        "relatedId": .string(destination.id),
                        "clientModifiedAt": .date(stamp),
                    ])))
            if let fee { try insertCreate(fee.row, body: fee.body) }
        }
    }

    @discardableResult
    func dropEventFromUnsentTransfers(_ eventId: String) throws -> Set<String> {
        try write {
            var clearedLegs: Set<String> = []
            for change in try store.changes()
            where change.changeTarget == .transfer && change.changeKind == .create && change.isUnsent {
                guard case .object(var body) = try change.payloadValue(), body["eventId"] == .string(eventId) else { continue }
                let legIds = change.rowIds
                body.removeValue(forKey: "eventId")
                try change.setPayload(.object(body))
                for id in legIds {
                    guard let record = try store.record(.transaction, id: id) else { continue }
                    var row = try record.decoded(TransactionDTO.self)
                    guard row.eventId == eventId else { continue }
                    row.eventId = nil
                    record.apply(try StoredRow(row))
                    clearedLegs.insert(id)
                }
            }
            return clearedLegs
        }
    }

    /// Re-queues a failed change and the changes it blocked. Ignores changes that are not failed.
    func retry(seq: Int64) throws {
        guard let change = try store.change(seq: seq), change.changeStatus == .failed else { return }
        try write {
            for blocked in try uniqueChanges(forRows: change.rowIds) where blocked.changeStatus == .failed {
                blocked.changeStatus = .queued
                blocked.attempts = 0
                blocked.lastError = nil
                blocked.lastStatus = 0
            }
        }
    }

    /// Throws away all unsynced changes to the item (and its transfer twin), then restores
    /// each row to its server version (or removes it if the server never had it).
    /// Ignores changes that are not failed.
    func discard(seq: Int64) throws {
        guard let change = try store.change(seq: seq), change.changeStatus == .failed else { return }
        try write {
            let entity = change.changeTarget.entity
            var rowIds = change.rowIds
            if entity == .transaction {
                for id in change.rowIds {
                    if let record = try store.record(.transaction, id: id),
                        let twin = try record.decoded(TransactionDTO.self).relatedTransactionId,
                        try store.record(.transaction, id: twin) != nil, !rowIds.contains(twin)
                    {
                        rowIds.append(twin)
                    }
                }
            }
            for stale in try uniqueChanges(forRows: rowIds) {
                store.context.delete(stale)
            }
            for id in rowIds {
                guard let record = try store.record(entity, id: id) else { continue }
                if let server = record.serverJSON {
                    record.apply(try entity.storedRow(from: JSONValue.decode(from: server)))
                    record.deletedLocally = false
                    record.balancePending = false
                    record.balanceBase = nil
                } else {
                    store.context.delete(record)
                }
            }
        }
    }

    private func uniqueChanges(forRows ids: [String]) throws -> [PendingChange] {
        var seen = Set<PersistentIdentifier>()
        return try ids.flatMap { try store.changes(forRow: $0) }
            .filter { seen.insert($0.persistentModelID).inserted }
            .sorted { $0.seq < $1.seq }
    }

    private func enqueue(_ target: ChangeTarget, rowId: String, kind: ChangeKind, payload: JSONValue) throws {
        store.context.insert(
            try PendingChange(
                seq: try store.nextChangeSeq(), target: target, rowId: rowId,
                kind: kind, payload: payload, createdAt: now()))
    }

    func batch<Result>(_ body: () throws -> Result) throws -> Result {
        try write(body)
    }

    private func write<Result>(_ changes: () throws -> Result) throws -> Result {
        batchDepth += 1
        defer { batchDepth -= 1 }
        let result: Result
        do {
            result = try changes()
            if batchDepth == 1 { try store.save() }
        } catch {
            if batchDepth == 1 { store.context.rollback() }
            throw error
        }
        if batchDepth == 1 { onWrite() }
        return result
    }
}
