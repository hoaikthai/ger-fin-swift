import Foundation
import SwiftData

enum ChangeKind: String, Sendable {
    case create, update, delete
}

enum ChangeStatus: String, Sendable {
    case queued, failed
}

/// One queued local edit, replayed to the API in `seq` order.
@Model
final class PendingChange {
    var seq: Int64
    /// `ChangeTarget` raw value.
    var target: String
    var rowId: String
    /// `ChangeKind` raw value.
    var kind: String
    /// Request body (JSON object); for updates only the changed fields.
    var payload: Data
    /// Incremented before each send; `0` means the server has never seen it.
    var attempts: Int
    var lastError: String?
    /// HTTP status of the rejection stored in `lastError`; `0` when that text is a local message.
    var lastStatus: Int = 0
    /// `ChangeStatus` raw value.
    var status: String
    var createdAt: Date

    init(seq: Int64, target: ChangeTarget, rowId: String, kind: ChangeKind, payload: JSONValue, createdAt: Date) throws {
        self.seq = seq
        self.target = target.rawValue
        self.rowId = rowId
        self.kind = kind.rawValue
        self.payload = try payload.data()
        attempts = 0
        lastError = nil
        lastStatus = 0
        status = ChangeStatus.queued.rawValue
        self.createdAt = createdAt
    }

    var changeTarget: ChangeTarget { ChangeTarget(rawValue: target) ?? .transaction }
    var changeKind: ChangeKind { ChangeKind(rawValue: kind) ?? .update }

    var changeStatus: ChangeStatus {
        get { ChangeStatus(rawValue: status) ?? .queued }
        set { status = newValue.rawValue }
    }

    /// Queued and never sent: later edits may still be merged into it.
    var isUnsent: Bool { attempts == 0 && changeStatus == .queued }

    /// Rows this change touches: both legs for a transfer.
    var rowIds: [String] {
        guard changeTarget == .transfer, case .string(let related)? = (try? payloadValue())?["relatedId"] else {
            return [rowId]
        }
        return [rowId, related]
    }

    func payloadValue() throws -> JSONValue {
        try JSONValue.decode(from: payload)
    }

    func setPayload(_ value: JSONValue) throws {
        payload = try value.data()
    }
}
