import Foundation
import SwiftData

/// Single-row sync bookkeeping.
@Model
final class SyncState {
    var cursor: Int64
    var lastSyncedAt: Date?
    var ownerUserId: String?
    /// USD-based rates as `[currency: rate]` JSON.
    var ratesJSON: Data?
    var nextChangeSeq: Int64
    var needsFullPull: Bool = false

    init() {
        cursor = 0
        lastSyncedAt = nil
        ownerUserId = nil
        ratesJSON = nil
        nextChangeSeq = 1
    }
}
