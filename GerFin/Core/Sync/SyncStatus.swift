import Foundation
import Observation

/// What the sync banner shows.
@MainActor
@Observable
final class SyncStatus {
    enum Phase: Equatable {
        case idle
        case syncing
        case offline
        case needsSignIn
        case error(String)
    }

    var phase: Phase = .idle {
        didSet {
            switch phase {
            case .error(let message): lastError = message
            case .syncing: break
            case .idle, .offline, .needsSignIn: lastError = nil
            }
        }
    }
    private(set) var lastError: String?
    var lastSyncedAt: Date?
    var pendingCount = 0
    var failedCount = 0
}
