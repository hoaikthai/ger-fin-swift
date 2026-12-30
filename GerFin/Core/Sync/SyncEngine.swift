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
    static let feedVersion = 2
    static let feedVersionKey = "sync.feedVersion"

    /// Thrown inside a run when `stop()` invalidated it; never surfaces.
    private struct Stopped: Error {}

    let status: SyncStatus
    private let store: LocalStore
    private let api: any APIClient
    private let network: any NetworkMonitoring
    private let defaults: UserDefaults
    private let now: () -> Date
    private let sleep: @Sendable (Duration) async throws -> Void
    private var current: Task<Void, Never>?
    private var followUpRequested = false
    private var scheduled: Task<Void, Never>?
    private var generation = 0
    private(set) var backoff: Duration = .zero

    init(
        store: LocalStore, api: any APIClient, network: any NetworkMonitoring, status: SyncStatus = SyncStatus(),
        defaults: UserDefaults = .standard, now: @escaping () -> Date = Date.init,
        sleep: @escaping @Sendable (Duration) async throws -> Void = { try await Task.sleep(for: $0) }
    ) {
        self.store = store
        self.api = api
        self.network = network
        self.status = status
        self.defaults = defaults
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
        backoff = .zero
        if let current { await current.value }
        status.phase = .idle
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
            try await pullAndRefresh(generation: run)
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

    private func pullAndRefresh(generation run: Int) async throws {
        let startedAt = now()
        try await pullChanges(generation: run)
        try settleBalances(confirmedBefore: startedAt)
        try await refreshRates(generation: run)
    }

    /// The delayed retry replaces any follow-up requested during this run.
    private func scheduleRetry() {
        backoff = backoff == .zero ? Self.firstBackoff : min(backoff * 2, Self.maxBackoff)
        followUpRequested = false
        requestSync(after: backoff)
    }

    // MARK: Push

    private func pushQueuedChanges(generation run: Int) async throws {
        for change in try store.changes(status: .queued) {
            // Earlier iterations may have deleted (410) or failed (blocked) this change.
            guard isAlive(change), change.changeStatus == .queued else { continue }
            if try isBlocked(change) {
                try markFailed(change, status: 0, message: Self.blockedMessage)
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
                try markFailed(change, status: status, message: message)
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
        // Read the reply before removing the change, so an unreadable reply leaves it queued.
        let rows =
            kind == .delete
            ? []
            : try
                (isTransfer
                ? [reply["sourceTransaction"], reply["destinationTransaction"]].compactMap { $0 }
                : [reply]).map { try entity.storedRow(from: $0) }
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
            for row in rows {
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

    private func markFailed(_ change: PendingChange, status: Int, message: String) throws {
        change.changeStatus = .failed
        change.lastError = message
        change.lastStatus = status
        for later in try relatedChanges(change) where later.seq > change.seq && later.changeStatus == .queued {
            later.changeStatus = .failed
            later.lastError = Self.blockedMessage
            later.lastStatus = 0
        }
        try store.save()
    }

    // MARK: Pull

    private func pullChanges(generation run: Int) async throws {
        var restartedThisRun = false
        if defaults.integer(forKey: Self.feedVersionKey) < Self.feedVersion {
            try store.state().needsFullPull = true
            try store.save()
        }
        var fullPull = try store.state().needsFullPull
        var fullPullCursor: Int64 = 0
        var seen: Set<String> = []
        while true {
            let cursor = fullPull ? fullPullCursor : try store.state().cursor
            let page: SyncChanges
            do {
                page = try await api.send(Endpoints.syncChanges(cursor: cursor))
            } catch APIError.server(status: 409, _) where !restartedThisRun {
                try checkGeneration(run)
                restartedThisRun = true
                fullPull = true
                fullPullCursor = 0
                seen = []
                let state = try store.state()
                state.needsFullPull = true
                state.cursor = 0
                try store.save()
                continue
            }
            try checkGeneration(run)
            try apply(page)
            if fullPull {
                try seen.formUnion(seenKeys(in: page))
                fullPullCursor = page.cursor
                if !page.hasMore {
                    try purgeUnseen(seen)
                    let state = try store.state()
                    state.cursor = page.cursor
                    state.needsFullPull = false
                }
                try store.save()
                if !page.hasMore { defaults.set(Self.feedVersion, forKey: Self.feedVersionKey) }
            } else {
                try store.state().cursor = page.cursor
                try store.save()
            }
            if !page.hasMore { return }
        }
    }

    private func seenKey(_ entity: SyncEntity, _ id: String) -> String {
        "\(entity.rawValue)/\(id)"
    }

    private func seenKeys(in page: SyncChanges) throws -> Set<String> {
        var keys = Set(try page.storedRows().map { seenKey($0.0, $0.1.id) })
        for ref in page.deleted {
            if let entity = SyncEntity(rawValue: ref.entity) { keys.insert(seenKey(entity, ref.id)) }
        }
        return keys
    }

    private func purgeUnseen(_ seen: Set<String>) throws {
        let changedRows = Set(try store.changes().flatMap(\.rowIds))
        for entity in SyncEntity.allCases {
            for record in try store.records(entity, includeDeleted: true)
            where record.serverJSON != nil && !seen.contains(seenKey(entity, record.rowId)) {
                guard !changedRows.contains(record.rowId) else { continue }
                store.context.delete(record)
            }
        }
    }

    private func apply(_ page: SyncChanges) throws {
        for (entity, row) in try page.storedRows() {
            if let record = try store.record(entity, id: row.id) {
                record.serverJSON = row.json
                // Local intent wins until its push resolves.
                guard try !store.hasChanges(forRow: row.id) else {
                    if entity == .account { try rebaseBalance(of: record, onto: row) }
                    continue
                }
                record.apply(row)
                record.deletedLocally = false
            } else {
                store.context.insert(EntityRecord(table: entity, stored: row, confirmed: true))
            }
        }
        for ref in page.deleted {
            guard let entity = SyncEntity(rawValue: ref.entity),
                let record = try store.record(entity, id: ref.id),
                try !store.hasChanges(forRow: ref.id)
            else { continue }
            store.context.delete(record)
        }
    }

    private func rebaseBalance(of record: EntityRecord, onto row: StoredRow) throws {
        let server = try JSONCoding.decoder.decode(AccountDTO.self, from: row.json)
        var local = try record.decoded(AccountDTO.self)
        var delta: Decimal = 0
        if let localStart = local.initialBalance, let serverStart = server.initialBalance { delta = localStart - serverStart }
        local.balance = server.balance + delta
        record.replaceJSON(try StoredRow(local).json)
    }

    /// After a complete pull that started at `start`, the pulled account balances include every
    /// transaction push confirmed before `start`, so those no longer add a pending effect.
    private func settleBalances(confirmedBefore start: Date) throws {
        for record in try store.balancePendingRecords() {
            guard let confirmedAt = record.confirmedAt, confirmedAt <= start,
                try !store.hasChanges(forRow: record.rowId)
            else { continue }
            if record.deletedLocally {
                store.context.delete(record)
            } else {
                record.balancePending = false
                record.balanceBase = nil
            }
        }
        try store.save()
    }

    private func refreshRates(generation run: Int) async throws {
        let rows = try await api.send(Endpoints.exchangeRates())
        try checkGeneration(run)
        var rates: [String: Double] = [:]
        for row in rows where row.baseCurrency == "USD" {
            if rates[row.targetCurrency] == nil { rates[row.targetCurrency] = row.rate }
        }
        try store.setRates(rates)
        try store.save()
    }
}
