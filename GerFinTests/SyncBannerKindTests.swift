import Foundation
import Testing

@testable import GerFin

struct SyncBannerKindTests {
    let synced = Date(timeIntervalSince1970: 1_800_000_000)

    @Test func signInOutranksEverything() {
        #expect(SyncBannerKind.resolve(phase: .needsSignIn, failedCount: 3, lastSyncedAt: synced) == .signIn)
    }

    @Test func offlineShowsLastSync() {
        #expect(SyncBannerKind.resolve(phase: .offline, failedCount: 2, lastSyncedAt: synced) == .offline(lastSyncedAt: synced))
    }

    @Test func failedChangesBeforeErrorsAndSyncing() {
        #expect(SyncBannerKind.resolve(phase: .syncing, failedCount: 2, lastSyncedAt: nil) == .failed(2))
        #expect(SyncBannerKind.resolve(phase: .error("x"), failedCount: 1, lastSyncedAt: nil) == .failed(1))
    }

    @Test func errorThenSyncingThenNothing() {
        #expect(SyncBannerKind.resolve(phase: .error("boom"), failedCount: 0, lastSyncedAt: nil) == .error("boom"))
        #expect(SyncBannerKind.resolve(phase: .syncing, failedCount: 0, lastSyncedAt: nil) == .syncing)
        #expect(SyncBannerKind.resolve(phase: .idle, failedCount: 0, lastSyncedAt: synced) == .none)
    }

    @Test func retryKeepsTheLastError() {
        #expect(SyncBannerKind.resolve(phase: .syncing, failedCount: 0, lastSyncedAt: nil, lastError: "boom") == .error("boom"))
    }

    @Test func failedChangesOutrankAKeptError() {
        #expect(SyncBannerKind.resolve(phase: .syncing, failedCount: 2, lastSyncedAt: nil, lastError: "boom") == .failed(2))
    }
}
