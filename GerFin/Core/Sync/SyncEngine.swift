import Foundation

/// Pushes queued changes and pulls server changes (design §6). Main actor, same context as the
/// writer: a change is marked sent (`attempts += 1`, saved) before its request, so an edit made
/// while it is in flight is queued separately instead of merged into it.
///
/// Every `await` is followed by a generation check (`stop()` invalidates running work) and, before
/// a `PendingChange` is touched, a liveness check (the change may have been discarded meanwhile).
@MainActor
final class SyncEngine {
    static let blockedMessage = String(localized: "sync.blocked")
    /// Rejections that need the user (retry or discard) rather than another attempt.
    private static let rejectedStatuses: Set<Int> = [400, 403, 404, 409, 422]
    private static let firstBackoff: Duration = .seconds(2)
    private static let maxBackoff: Duration = .seconds(300)

    /// Thrown inside a run when `stop()` invalidated it; never surfaces.
    private struct Stopped: Error {}

    let status: SyncStatus
    private let store: LocalStore
    private let api: any APIClient
    private let network: any NetworkMonitoring
    private let now: () -> Date
    private let sleep: @Sendable (Duration) async throws -> Void
    private var current: Task<Void, Never>?
    private var followUpRequested = false
    private var scheduled: Task<Void, Never>?
    private var generation = 0
    private(set) var backoff: Duration = .zero

    init(store: LocalStore, api: any APIClient, network: any NetworkMonitoring, status: SyncStatus = SyncStatus(),
         now: @escaping () -> Date = Date.init,
         sleep: @escaping @Sendable (Duration) async throws -> Void = { try await Task.sleep(for: $0) }) {
        self.store = store
        self.api = api
        self.network = network
        self.status = status
        self.now = now
        self.sleep = sleep
    }

    /// Syncs after `delay`; a newer request replaces a pending delayed one.
    func requestSync(after delay: Duration = .zero) {
        scheduled?.cancel()
        scheduled = Task { [sleep] in
            if delay > .zero {
                do { try await sleep(delay) } catch { return }
            }
            guard !Task.isCancelled else { return }
            await self.syncNow()
        }
    }

    /// Runs a sync. If one is already running, waits for it and guarantees exactly one more run
    /// after it, however many requests arrive meanwhile.
    func syncNow() async {
        if let current {
            followUpRequested = true
            await current.value
            return
        }
        let run = Task { await self.runUntilSettled() }
        current = run
        await run.value
    }

    /// Cancels any scheduled request and waits for the running one to bail out. Nothing from an
    /// in-flight request is applied afterwards. A later `requestSync` works normally.
    func stop() async {
        generation += 1
        scheduled?.cancel()
        scheduled = nil
        followUpRequested = false
        if let current { await current.value }
    }

    func refreshCounts() {
        do {
            let changes = try store.changes()
            status.pendingCount = changes.filter { $0.changeStatus == .queued }.count
            status.failedCount = changes.filter { $0.changeStatus == .failed }.count
            status.lastSyncedAt = try store.state().lastSyncedAt
        } catch {
            status.phase = .error(String(localized: "errors.unexpected"))
        }
    }

    private func runUntilSettled() async {
        repeat {
            followUpRequested = false
            await runOnce(generation: generation)
        } while followUpRequested
        current = nil
    }

    private func checkGeneration(_ expected: Int) throws {
        guard generation == expected else { throw Stopped() }
    }

    private func isAlive(_ change: PendingChange) -> Bool {
        change.modelContext != nil && !change.isDeleted
    }

    private func runOnce(generation run: Int) async {
        guard network.isOnline else {
            status.phase = .offline
            refreshCounts()
            return
        }
        status.phase = .syncing
        do {
            try await pushQueuedChanges(generation: run)
            try await pullAndRefresh()
            try checkGeneration(run)
            try store.state().lastSyncedAt = now()
            try store.save()
            status.phase = .idle
            backoff = .zero
        } catch is Stopped {
            status.phase = .idle
            return
        } catch APIError.unauthorized {
            status.phase = .needsSignIn
        } catch let error as APIError where error.isRetryable {
            status.phase = network.isOnline ? .error(error.userMessage) : .offline
            scheduleRetry()
        } catch let error as APIError {
            status.phase = .error(error.userMessage)
        } catch {
            status.phase = .error(String(localized: "errors.unexpected"))
        }
        refreshCounts()
    }

    /// Task 9 replaces this with the change-feed pull and the rates refresh.
    private func pullAndRefresh() async throws {}

    private func scheduleRetry() {
        backoff = backoff == .zero ? Self.firstBackoff : min(backoff * 2, Self.maxBackoff)
        requestSync(after: backoff)
    }

    // MARK: Push

    private func pushQueuedChanges(generation run: Int) async throws {
        for change in try store.changes(status: .queued) {
            // Earlier iterations may have deleted (410) or failed (blocked) this change.
            guard isAlive(change), change.changeStatus == .queued else { continue }
            if try isBlocked(change) {
                try markFailed(change, message: Self.blockedMessage)
                continue
            }
            change.attempts += 1
            try store.save()
            let request = try pushRequest(for: change)
            let outcome: Result<JSONValue, Error>
            do {
                outcome = .success(try await api.send(Endpoints.push(request.method, request.path, body: request.body)))
            } catch {
                outcome = .failure(error)
            }
            try checkGeneration(run)
            switch outcome {
            case .success(let reply):
                // Discarded while in flight: leave the records; the next pull reconciles.
                guard isAlive(change) else { continue }
                try applyAccepted(change, reply: reply)
            case .failure(APIError.server(status: 410, _)):
                guard isAlive(change) else { continue }
                try applyGone(change)
            case .failure(APIError.server(let status, let message)) where Self.rejectedStatuses.contains(status):
                guard isAlive(change) else { continue }
                try markFailed(change, message: message)
            case .failure(let error):
                throw error
            }
        }
    }

    private func pushRequest(for change: PendingChange) throws -> (method: HTTPMethod, path: String, body: JSONValue?) {
        let body = try change.payloadValue()
        let target = change.changeTarget
        switch (target, change.changeKind) {
        case (.transfer, _): return (.post, "transfers", body)
        case (.userSettings, _): return (.patch, SyncEntity.userSettings.path, body)
        case (_, .create): return (.post, target.entity.path, body)
        case (_, .update): return (.patch, "\(target.entity.path)/\(change.rowId)", body)
        case (_, .delete): return (.delete, "\(target.entity.path)/\(change.rowId)", nil)
        }
    }

    private func relatedChanges(_ change: PendingChange) throws -> [PendingChange] {
        try change.rowIds.flatMap { try store.changes(forRow: $0) }
    }

    private func isBlocked(_ change: PendingChange) throws -> Bool {
        try relatedChanges(change).contains { $0.seq < change.seq && $0.changeStatus == .failed }
    }

    private func applyAccepted(_ change: PendingChange, reply: JSONValue) throws {
        let entity = change.changeTarget.entity
        let rowIds = change.rowIds
        let kind = change.changeKind
        let isTransfer = change.changeTarget == .transfer
        let confirmedAt = now()
        store.context.delete(change)
        try store.save()

        switch kind {
        case .delete:
            for id in rowIds {
                guard let record = try store.record(entity, id: id) else { continue }
                // A transaction stays (hidden) until a later pull settles its balance effect.
                if entity == .transaction { record.confirmedAt = confirmedAt } else { store.context.delete(record) }
            }
        case .create, .update:
            let rows = isTransfer ? [reply["sourceTransaction"], reply["destinationTransaction"]].compactMap { $0 } : [reply]
            for value in rows {
                let row = try entity.storedRow(from: value)
                guard let record = try store.record(entity, id: row.id) else { continue }
                record.serverJSON = row.json
                record.confirmedAt = confirmedAt
                // A newer local edit is still queued: keep it as the current version.
                if try !store.hasChanges(forRow: row.id) { record.apply(row) }
            }
        }
        try store.save()
    }

    private func applyGone(_ change: PendingChange) throws {
        let entity = change.changeTarget.entity
        for id in change.rowIds {
            for related in try store.changes(forRow: id) { store.context.delete(related) }
            if let record = try store.record(entity, id: id) { store.context.delete(record) }
        }
        try store.save()
    }

    private func markFailed(_ change: PendingChange, message: String) throws {
        change.changeStatus = .failed
        change.lastError = message
        for later in try relatedChanges(change) where later.seq > change.seq && later.changeStatus == .queued {
            later.changeStatus = .failed
            later.lastError = Self.blockedMessage
        }
        try store.save()
    }
}
