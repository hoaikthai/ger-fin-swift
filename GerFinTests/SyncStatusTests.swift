import Testing

@testable import GerFin

@MainActor
struct SyncStatusTests {
    @Test func errorIsKeptWhileARetryRuns() {
        let status = SyncStatus()
        status.phase = .error("boom")
        status.phase = .syncing
        #expect(status.lastError == "boom")
    }

    @Test func successClearsTheError() {
        let status = SyncStatus()
        status.phase = .error("boom")
        status.phase = .syncing
        status.phase = .idle
        #expect(status.lastError == nil)
    }

    @Test func signInAndOfflineClearTheError() {
        let status = SyncStatus()
        status.phase = .error("boom")
        status.phase = .needsSignIn
        #expect(status.lastError == nil)
        status.phase = .error("boom")
        status.phase = .offline
        #expect(status.lastError == nil)
    }
}
