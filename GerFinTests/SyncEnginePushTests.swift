import Foundation
import Synchronization
import Testing
@testable import GerFin

@MainActor
struct SyncEnginePushTests {
    /// Counts `now()` calls: one per confirmed push plus one per completed run.
    final class Clock: Sendable {
        let calls = Mutex(0)
    }

    let api = StubAPIClient(replies: [:])
    let store: LocalStore
    let writer: ChangeWriter
    let network = FixedNetworkMonitor(isOnline: true)
    let clock = Clock()
    let engine: SyncEngine

    init() throws {
        store = try Fixtures.store()
        writer = ChangeWriter(store: store)
        let clock = clock
        // Backoff retries are recorded in `engine.backoff`; the delayed run itself is cancelled.
        engine = SyncEngine(store: store, api: api, network: network,
                            now: { clock.calls.withLock { $0 += 1 }; return Date() },
                            sleep: { _ in throw CancellationError() })
    }

    private func reply(_ row: TransactionDTO) throws -> StubAPIClient.Reply {
        .json(String(decoding: try JSONCoding.makeEncoder().encode(row), as: UTF8.self))
    }

    private func pushes() -> [String] {
        api.requests.map { "\($0.method.rawValue) \($0.path)" }
    }

    @Test func pushesQueuedChangesInOrderAndAppliesReplies() async throws {
        try writer.create(Fixtures.transaction("t1", description: "lunch"), body: .object(["description": .string("lunch")]))
        try Fixtures.seed(store, [Fixtures.account("a1")])
        var account = Fixtures.account("a1")
        account.name = "Wallet"
        try writer.update(account, changes: .object(["name": .string("Wallet")]))
        api.setReply(try reply(Fixtures.transaction("t1", description: "Lunch (server)")), for: "POST transactions")
        api.setReply(.json(#"{"id":"a1","name":"Wallet","currency":"VND","balance":1000000,"isActive":true,"baseCurrency":"VND"}"#),
                     for: "PATCH accounts/a1")

        await engine.syncNow()

        #expect(pushes() == ["POST transactions", "PATCH accounts/a1"])
        #expect(try store.changes().isEmpty)
        let record = try #require(try store.record(.transaction, id: "t1"))
        #expect(try record.decoded(TransactionDTO.self).description == "Lunch (server)")
        #expect(record.serverJSON == record.json)
        #expect(record.confirmedAt != nil)
        #expect(engine.status.phase == .idle)
        #expect(engine.status.lastSyncedAt != nil)
        #expect(engine.status.pendingCount == 0)
    }

    @Test func requestBodiesUseMethodsAndPaths() async throws {
        try Fixtures.seed(store, [Fixtures.transaction("t1"), Fixtures.settings()])
        try writer.delete(.transaction, id: "t1")
        var settings = Fixtures.settings()
        settings.baseCurrency = "USD"
        try writer.update(settings, changes: .object(["baseCurrency": .string("USD")]))
        api.setReply(.json(#"{"message":"deleted"}"#), for: "DELETE transactions/t1")
        api.setReply(.json(#"{"id":"settings-1","cashFlowMonths":3,"yearOverYearYears":2,"baseCurrency":"USD","defaultAccountId":null}"#),
                     for: "PATCH users/settings")

        await engine.syncNow()

        #expect(pushes() == ["DELETE transactions/t1", "PATCH users/settings"])
        #expect(api.requests[0].body == nil)
        let body = try JSONValue.decode(from: try #require(api.requests[1].body))
        #expect(body["baseCurrency"] == .string("USD"))
        #expect(body["clientModifiedAt"] != nil)
        // A confirmed delete keeps the hidden transaction until its balance effect settles (Task 9).
        #expect(try #require(try store.record(.transaction, id: "t1")).deletedLocally)
    }

    @Test func transferIsOnePostAndConfirmsBothLegs() async throws {
        try writer.createTransfer(source: Fixtures.transaction("src", amount: -5, relatedId: "dst"),
                                  destination: Fixtures.transaction("dst", amount: 5, account: "acc-2", relatedId: "src"),
                                  body: .object(["amount": .number(5)]))
        let src = Fixtures.transaction("src", amount: -5, relatedId: "dst")
        let dst = Fixtures.transaction("dst", amount: 5, account: "acc-2", relatedId: "src")
        let pair = #"{"sourceTransaction":"# + String(decoding: try JSONCoding.makeEncoder().encode(src), as: UTF8.self)
            + #","destinationTransaction":"# + String(decoding: try JSONCoding.makeEncoder().encode(dst), as: UTF8.self) + "}"
        api.setReply(.json(pair), for: "POST transfers")

        await engine.syncNow()

        #expect(pushes() == ["POST transfers"])
        #expect(try store.record(.transaction, id: "src")?.confirmedAt != nil)
        #expect(try store.record(.transaction, id: "dst")?.serverJSON != nil)
    }

    @Test func editDuringInFlightCreateIsKept() async throws {
        let row = Fixtures.transaction("t1", description: "first")
        try writer.create(row, body: .object(["description": .string("first")]))
        api.setReply(try reply(row), for: "POST transactions")
        let writer = writer
        api.setOnSend { request in
            guard request.method == .post else { return }
            await MainActor.run {
                var edited = row
                edited.description = "second"
                do {
                    try writer.update(edited, changes: .object(["description": .string("second")]))
                } catch {
                    Issue.record("update failed: \(error)")
                }
            }
        }

        await engine.syncNow()

        let record = try #require(try store.record(.transaction, id: "t1"))
        #expect(try record.decoded(TransactionDTO.self).description == "second")
        // The edit is still queued as its own update; the push reply did not overwrite it.
        #expect(pushes() == ["POST transactions"])
        let remaining = try store.changes()
        #expect(remaining.count == 1)
        #expect(remaining.first?.changeKind == .update)
    }

    @Test func resendsChangeWithPriorAttempts() async throws {
        try writer.create(Fixtures.transaction("t1"), body: .object([:]))
        try #require(try store.changes().first).attempts = 1
        try store.save()
        api.setReply(try reply(Fixtures.transaction("t1")), for: "POST transactions")

        await engine.syncNow()

        #expect(pushes() == ["POST transactions"])
        #expect(try store.changes().isEmpty)
    }

    @Test func goneRemovesRecordAndItsChanges() async throws {
        try Fixtures.seed(store, [Fixtures.account("a1")])
        var account = Fixtures.account("a1")
        account.name = "x"
        try writer.update(account, changes: .object(["name": .string("x")]))
        try #require(try store.changes().first).attempts = 1
        try store.save()
        account.name = "y"
        try writer.update(account, changes: .object(["name": .string("y")]))
        api.setReply(.failure(.server(status: 410, message: "This item was deleted")), for: "PATCH accounts/a1")

        await engine.syncNow()

        #expect(try store.record(.account, id: "a1") == nil)
        #expect(try store.changes().isEmpty)
        #expect(pushes() == ["PATCH accounts/a1"])
    }

    @Test func rejectionFailsTheChangeAndBlocksLaterOnesForThatRow() async throws {
        try writer.create(Fixtures.transaction("bad"), body: .object([:]))
        try #require(try store.changes().first).attempts = 1
        try store.save()
        var edited = Fixtures.transaction("bad")
        edited.description = "edit"
        try writer.update(edited, changes: .object(["description": .string("edit")]))
        try writer.create(Fixtures.transaction("good"), body: .object([:]))
        api.setReplies([.failure(.server(status: 422, message: "Category not found")), try reply(Fixtures.transaction("good"))],
                       for: "POST transactions")

        await engine.syncNow()

        let bad = try store.changes(forRow: "bad")
        #expect(bad.map(\.changeStatus) == [.failed, .failed])
        #expect(bad.first?.lastError == "Category not found")
        #expect(bad.last?.lastError == SyncEngine.blockedMessage)
        #expect(try store.hasChanges(forRow: "good") == false)
        #expect(pushes() == ["POST transactions", "POST transactions"])
        #expect(engine.status.failedCount == 2)
    }

    @Test func networkErrorStopsTheRunAndBacksOff() async throws {
        try writer.create(Fixtures.transaction("t1"), body: .object([:]))
        try writer.create(Fixtures.transaction("t2"), body: .object([:]))
        api.setReply(.failure(.network(.notConnectedToInternet)), for: "POST transactions")

        await engine.syncNow()

        #expect(pushes() == ["POST transactions"])
        #expect(try store.changes().map(\.changeStatus) == [.queued, .queued])
        #expect(engine.backoff == .seconds(2))
        #expect(engine.status.lastSyncedAt == nil)
        await engine.syncNow()
        #expect(engine.backoff == .seconds(4))
    }

    @Test func unauthorizedPausesForSignIn() async throws {
        try writer.create(Fixtures.transaction("t1"), body: .object([:]))
        api.setReply(.failure(.unauthorized), for: "POST transactions")

        await engine.syncNow()

        #expect(engine.status.phase == .needsSignIn)
        #expect(try store.changes().count == 1)
    }

    @Test func offlineSkipsTheRun() async throws {
        try writer.create(Fixtures.transaction("t1"), body: .object([:]))
        network.isOnline = false

        await engine.syncNow()

        #expect(api.requests.isEmpty)
        #expect(engine.status.phase == .offline)
        #expect(engine.status.pendingCount == 1)
    }

    @Test func overlappingRequestsRunExactlyOneFollowUp() async throws {
        try writer.create(Fixtures.transaction("t1"), body: .object([:]))
        api.setReply(try reply(Fixtures.transaction("t1")), for: "POST transactions")
        let engine = engine
        api.setOnSend { _ in
            await MainActor.run {
                Task { await engine.syncNow() }
                Task { await engine.syncNow() }
            }
        }

        await engine.syncNow()
        try await Task.sleep(for: .milliseconds(200))

        // Run 1 pushes (1 confirm + 1 completion); the two overlapping requests add exactly one
        // follow-up run (1 completion) that finds nothing to push.
        #expect(pushes() == ["POST transactions"])
        #expect(clock.calls.withLock { $0 } == 3)
    }

    /// Suspends a request mid-flight until `release()`; `waitUntilArrived()` returns once a push is in flight.
    final class Gate: Sendable {
        private let state = Mutex<(arrived: Bool, released: Bool)>((false, false))
        func arrive() async {
            state.withLock { $0.arrived = true }
            while !state.withLock({ $0.released }) { try? await Task.sleep(for: .milliseconds(5)) }
        }
        func waitUntilArrived() async {
            while !state.withLock({ $0.arrived }) { try? await Task.sleep(for: .milliseconds(5)) }
        }
        func release() { state.withLock { $0.released = true } }
    }

    @Test func changeDiscardedMidFlightIsNotApplied() async throws {
        try writer.create(Fixtures.transaction("t1", description: "mine"), body: .object([:]))
        api.setReply(try reply(Fixtures.transaction("t1", description: "server")), for: "POST transactions")
        let store = store
        api.setOnSend { _ in
            await MainActor.run {
                for change in (try? store.changes()) ?? [] { store.context.delete(change) }
                try? store.save()
            }
        }

        await engine.syncNow()

        let record = try #require(try store.record(.transaction, id: "t1"))
        #expect(try record.decoded(TransactionDTO.self).description == "mine")
        #expect(record.serverJSON == nil)
        #expect(record.confirmedAt == nil)
        #expect(try store.changes().isEmpty)
        #expect(pushes() == ["POST transactions"])
    }

    @Test func stopDuringInFlightPushAppliesNothingAndSendsNothingMore() async throws {
        try writer.create(Fixtures.transaction("t1", description: "mine"), body: .object([:]))
        try writer.create(Fixtures.transaction("t2"), body: .object([:]))
        api.setReply(try reply(Fixtures.transaction("t1", description: "server")), for: "POST transactions")
        let gate = Gate()
        api.setOnSend { _ in await gate.arrive() }

        let run = Task { await engine.syncNow() }
        await gate.waitUntilArrived()
        let stopping = Task { await engine.stop() }
        gate.release()
        await stopping.value
        await run.value

        #expect(pushes() == ["POST transactions"])
        #expect(try store.changes().count == 2)
        #expect(try store.record(.transaction, id: "t1")?.serverJSON == nil)
        #expect(engine.status.lastSyncedAt == nil)
    }

    @Test func requestSyncAfterStopRunsNormally() async throws {
        try writer.create(Fixtures.transaction("t1"), body: .object([:]))
        api.setReply(try reply(Fixtures.transaction("t1")), for: "POST transactions")

        await engine.stop()
        engine.requestSync()
        for _ in 0..<200 where try !store.changes().isEmpty { try await Task.sleep(for: .milliseconds(10)) }

        #expect(pushes() == ["POST transactions"])
        #expect(try store.changes().isEmpty)
    }
}
