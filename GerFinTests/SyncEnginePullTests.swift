import Foundation
import Synchronization
import Testing

@testable import GerFin

@MainActor
struct SyncEnginePullTests {
    let api = StubAPIClient(replies: [:])
    let store: LocalStore
    let writer: ChangeWriter
    let engine: SyncEngine

    init() throws {
        store = try Fixtures.store()
        writer = ChangeWriter(store: store)
        engine = SyncEngine(
            store: store, api: api, network: FixedNetworkMonitor(isOnline: true), defaults: Fixtures.syncDefaults(),
            sleep: { _ in throw CancellationError() })
        api.setReply(
            .json(
                #"[{"baseCurrency":"USD","targetCurrency":"VND","rate":25000},{"baseCurrency":"USD","targetCurrency":"EUR","rate":0.9}]"#),
            for: "currencies/rates")
    }

    static func page(
        accounts: [AccountDTO] = [], transactions: [TransactionDTO] = [], events: [EventDTO] = [],
        people: [PersonDTO] = [], debtEntries: [DebtEntryDTO] = [],
        deleted: [(String, String)] = [], cursor: Int64, hasMore: Bool = false
    ) throws -> StubAPIClient.Reply {
        let encoder = JSONCoding.makeEncoder()
        func list(_ rows: [some Encodable]) throws -> String {
            "[" + (try rows.map { String(decoding: try encoder.encode($0), as: UTF8.self) }).joined(separator: ",") + "]"
        }
        let accountsJSON = try list(accounts)
        let transactionsJSON = try list(transactions)
        let eventsJSON = try list(events)
        let peopleJSON = try list(people)
        let debtEntriesJSON = try list(debtEntries)
        let deletedJSON = deleted.map { #"{"entity":"\#($0.0)","id":"\#($0.1)"}"# }.joined(separator: ",")
        return .json(
            #"{"changes":{"accounts":\#(accountsJSON),"categories":[],"transactions":\#(transactionsJSON),"budgets":[],"recurringTransactions":[],"userSettings":[],"events":\#(eventsJSON),"people":\#(peopleJSON),"debtEntries":\#(debtEntriesJSON)},"deleted":[\#(deletedJSON)],"cursor":\#(cursor),"hasMore":\#(hasMore)}"#
        )
    }

    private func pulledCursors() -> [String] {
        api.requests.filter { $0.path == "sync/changes" }
            .compactMap { $0.queryItems.first { $0.name == "cursor" }?.value }
    }

    private func upgradedEngine(_ defaults: UserDefaults) -> SyncEngine {
        SyncEngine(
            store: store, api: api, network: FixedNetworkMonitor(isOnline: true), defaults: defaults,
            sleep: { _ in throw CancellationError() })
    }

    @Test func feedUpgradePullsRowsBehindTheCursorOnce() async throws {
        let defaults = Fixtures.syncDefaults(version: 1)
        try Fixtures.seed(store, [Fixtures.transaction("t1", eventId: "e1")])
        try store.state().cursor = 50
        try store.save()
        api.setReply(
            try Self.page(transactions: [Fixtures.transaction("t1", eventId: "e1")], events: [Fixtures.event("e1")], cursor: 60),
            for: "sync/changes")

        await upgradedEngine(defaults).syncNow()

        #expect(try store.record(.event, id: "e1") != nil)
        #expect(pulledCursors() == ["0"])
        #expect(try store.state().cursor == 60)
        #expect(try !store.state().needsFullPull)
        #expect(defaults.integer(forKey: SyncEngine.feedVersionKey) == SyncEngine.feedVersion)

        await upgradedEngine(defaults).syncNow()

        #expect(pulledCursors() == ["0", "60"])
    }

    @Test func feedUpgradeIsRetriedUntilTheFullPullSucceeds() async throws {
        let defaults = Fixtures.syncDefaults(version: 1)
        try store.state().cursor = 50
        try store.save()
        api.setReplies(
            [.failure(.server(status: 500, message: "down")), try Self.page(events: [Fixtures.event("e1")], cursor: 60)],
            for: "sync/changes")

        await upgradedEngine(defaults).syncNow()

        #expect(try store.state().needsFullPull)
        #expect(defaults.integer(forKey: SyncEngine.feedVersionKey) == 1)

        await upgradedEngine(defaults).syncNow()

        #expect(pulledCursors() == ["0", "0"])
        #expect(try store.record(.event, id: "e1") != nil)
        #expect(defaults.integer(forKey: SyncEngine.feedVersionKey) == SyncEngine.feedVersion)
    }

    @Test func pullStoresPeopleAndDebtEntriesAndAppliesDeletions() async throws {
        try Fixtures.seed(store, [Fixtures.debtEntry("d2")])
        api.setReply(
            try Self.page(
                people: [Fixtures.person("p-1")], debtEntries: [Fixtures.debtEntry("d-1")],
                deleted: [("debtEntry", "d2")], cursor: 7),
            for: "sync/changes")

        await engine.syncNow()

        #expect(try store.record(.person, id: "p-1") != nil)
        #expect(try store.record(.debtEntry, id: "d-1") != nil)
        #expect(try store.record(.debtEntry, id: "d2") == nil)
        #expect(try store.state().cursor == 7)
    }

    @Test func pullsEveryPageAndSavesTheCursor() async throws {
        api.setReplies(
            [
                try Self.page(accounts: [Fixtures.account("a1")], cursor: 5, hasMore: true),
                try Self.page(transactions: [Fixtures.transaction("t1")], cursor: 9),
            ], for: "sync/changes")

        await engine.syncNow()

        #expect(try store.record(.account, id: "a1")?.serverJSON != nil)
        #expect(try store.record(.transaction, id: "t1") != nil)
        #expect(try store.state().cursor == 9)
        #expect(try store.rates() == ["VND": 25_000, "EUR": 0.9])
        #expect(engine.status.phase == .idle)
        #expect(api.requests.filter { $0.path == "sync/changes" }.count == 2)
    }

    @Test func pullDoesNotOverwriteRowsWithLocalChanges() async throws {
        try Fixtures.seed(store, [Fixtures.account("a1")])
        var local = Fixtures.account("a1")
        local.name = "Mine"
        try writer.update(local, changes: .object(["name": .string("Mine")]))
        // The push is rejected, so the edit stays as a failed local change while the pull runs.
        api.setReply(.failure(.server(status: 422, message: "nope")), for: "PATCH accounts/a1")
        var server = Fixtures.account("a1")
        server.name = "Theirs"
        api.setReply(try Self.page(accounts: [server], cursor: 3), for: "sync/changes")

        await engine.syncNow()

        let record = try #require(try store.record(.account, id: "a1"))
        #expect(try record.decoded(AccountDTO.self).name == "Mine")
        #expect(try JSONCoding.decoder.decode(AccountDTO.self, from: try #require(record.serverJSON)).name == "Theirs")
    }

    @Test func pullKeepsQueuedHiddenList() async throws {
        try Fixtures.seed(store, [Fixtures.settings()])
        let repository = SettingsRepository(store: store, writer: writer)
        try repository.setCategoryHidden("c1", hidden: true)
        api.setReply(.failure(.server(status: 422, message: "nope")), for: "PATCH users/settings")
        let server = String(decoding: try JSONCoding.makeEncoder().encode(Fixtures.settings()), as: UTF8.self)
        api.setReply(
            .json(
                #"{"changes":{"accounts":[],"categories":[],"transactions":[],"budgets":[],"recurringTransactions":[],"userSettings":[\#(server)]},"deleted":[],"cursor":3,"hasMore":false}"#
            ),
            for: "sync/changes")

        await engine.syncNow()

        let reader = LocalReader(store: store)
        #expect(try reader.hiddenCategoryIds() == ["c1"])
    }

    @Test func deletedRefsRemoveUnchangedRecords() async throws {
        try Fixtures.seed(store, [Fixtures.account("a1"), Fixtures.account("a2")])
        var edited = Fixtures.account("a2")
        edited.name = "keep"
        try writer.update(edited, changes: .object(["name": .string("keep")]))
        try #require(try store.changes().first).changeStatus = .failed
        try store.save()
        api.setReply(try Self.page(deleted: [("account", "a1"), ("account", "a2")], cursor: 4), for: "sync/changes")

        await engine.syncNow()

        #expect(try store.record(.account, id: "a1") == nil)
        #expect(try store.record(.account, id: "a2") != nil)
    }

    @Test func cursorAheadOfServerRestartsFromZero() async throws {
        try store.state().cursor = 99
        try store.save()
        api.setReplies(
            [
                .failure(.server(status: 409, message: "cursor is ahead")),
                try Self.page(accounts: [Fixtures.account("a1")], cursor: 3),
            ], for: "sync/changes")

        await engine.syncNow()

        #expect(try store.state().cursor == 3)
        #expect(try store.record(.account, id: "a1") != nil)
        #expect(engine.status.phase == .idle)
    }

    @Test func restartedPullDeletesConfirmedRecordsTheServerDidNotReturn() async throws {
        try Fixtures.seed(store, [Fixtures.account("gone"), Fixtures.account("kept"), Fixtures.account("removed")])
        try store.state().cursor = 99
        try store.save()
        api.setReplies(
            [
                .failure(.server(status: 409, message: "cursor is ahead")),
                try Self.page(accounts: [Fixtures.account("kept")], cursor: 3, hasMore: true),
                try Self.page(deleted: [("account", "removed")], cursor: 4),
            ], for: "sync/changes")

        await engine.syncNow()

        #expect(try store.record(.account, id: "gone") == nil)
        #expect(try store.record(.account, id: "kept") != nil)
        #expect(try store.record(.account, id: "removed") == nil)
    }

    @Test func restartedPullKeepsRecordsWithChangesAndNeverConfirmedRecords() async throws {
        try Fixtures.seed(store, [Fixtures.account("failed"), Fixtures.account("queued")])
        var failed = Fixtures.account("failed")
        failed.name = "edit"
        try writer.update(failed, changes: .object(["name": .string("edit")]))
        api.setReply(.failure(.server(status: 422, message: "nope")), for: "PATCH accounts/failed")
        try writer.create(Fixtures.transaction("fresh"), body: .object([:]))
        try #require(try store.record(.transaction, id: "fresh")).serverJSON = nil
        api.setReply(.failure(.server(status: 422, message: "nope")), for: "POST transactions")
        try store.state().cursor = 99
        try store.save()
        api.setReplies(
            [
                .failure(.server(status: 409, message: "cursor is ahead")),
                try Self.page(cursor: 3),
            ], for: "sync/changes")
        let writer = writer
        let edited = Mutex(false)
        api.setOnSend { request in
            guard request.path == "sync/changes",
                edited.withLock({
                    let first = !$0
                    $0 = true
                    return first
                })
            else { return }
            await MainActor.run {
                var queued = Fixtures.account("queued")
                queued.name = "edit"
                try? writer.update(queued, changes: .object(["name": .string("edit")]))
            }
        }

        await engine.syncNow()

        #expect(try store.changes(forRow: "failed").map(\.changeStatus) == [.failed])
        #expect(try store.changes(forRow: "queued").map(\.changeStatus) == [.queued])
        #expect(try store.record(.account, id: "failed") != nil)
        #expect(try store.record(.account, id: "queued") != nil)
        #expect(try store.record(.transaction, id: "fresh") != nil)
    }

    @Test func normalPullDeletesNothingThatIsAbsent() async throws {
        try Fixtures.seed(store, [Fixtures.account("a1"), Fixtures.account("a2")])
        api.setReply(try Self.page(accounts: [Fixtures.account("a1")], cursor: 3), for: "sync/changes")

        await engine.syncNow()

        #expect(try store.record(.account, id: "a2") != nil)
    }

    @Test func interruptedFullPullPurgesNothingAndTheNextRunFinishesIt() async throws {
        try Fixtures.seed(store, [Fixtures.account("gone")])
        try store.state().cursor = 99
        try store.save()
        api.setReplies(
            [
                .failure(.server(status: 409, message: "cursor is ahead")),
                try Self.page(accounts: [Fixtures.account("a1")], cursor: 3, hasMore: true),
                .failure(.network(.networkConnectionLost)),
            ], for: "sync/changes")

        await engine.syncNow()

        #expect(try store.record(.account, id: "gone") != nil)
        #expect(try store.state().needsFullPull)
        #expect(try store.state().cursor == 0)

        api.setReplies(
            [
                try Self.page(accounts: [Fixtures.account("a1")], cursor: 3, hasMore: true),
                try Self.page(accounts: [Fixtures.account("a2")], cursor: 6),
            ], for: "sync/changes")

        await engine.syncNow()

        #expect(try store.record(.account, id: "gone") == nil)
        #expect(try store.record(.account, id: "a2") != nil)
        #expect(try store.state().needsFullPull == false)
        #expect(try store.state().cursor == 6)
    }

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

    @Test func stopDuringFullPullLeavesTheFlagSetAndPurgesNothing() async throws {
        try Fixtures.seed(store, [Fixtures.account("gone")])
        try store.state().needsFullPull = true
        try store.save()
        api.setReply(try Self.page(accounts: [Fixtures.account("a1")], cursor: 3), for: "sync/changes")
        let gate = Gate()
        api.setOnSend { request in
            guard request.path == "sync/changes" else { return }
            await gate.arrive()
        }

        let run = Task { await engine.syncNow() }
        await gate.waitUntilArrived()
        let stopping = Task { await engine.stop() }
        gate.release()
        await stopping.value
        await run.value

        #expect(try store.record(.account, id: "gone") != nil)
        #expect(try store.state().needsFullPull)
    }

    @Test func completedFullPullClearsTheFlagSoTheNextPullDeletesNothingAbsent() async throws {
        try Fixtures.seed(store, [Fixtures.account("gone"), Fixtures.account("kept")])
        try store.state().needsFullPull = true
        try store.save()
        api.setReply(try Self.page(accounts: [Fixtures.account("kept")], cursor: 3), for: "sync/changes")

        await engine.syncNow()

        #expect(try store.record(.account, id: "gone") == nil)
        #expect(try store.state().needsFullPull == false)

        try Fixtures.seed(store, [Fixtures.account("later")])
        api.setReply(try Self.page(cursor: 4), for: "sync/changes")

        await engine.syncNow()

        #expect(try store.record(.account, id: "later") != nil)
        #expect(try store.record(.account, id: "kept") != nil)
    }

    @Test func failedPageKeepsCursorOfLastAppliedPage() async throws {
        api.setReplies(
            [
                try Self.page(accounts: [Fixtures.account("a1")], cursor: 5, hasMore: true),
                .failure(.network(.networkConnectionLost)),
            ], for: "sync/changes")

        await engine.syncNow()

        #expect(try store.state().cursor == 5)
        #expect(try store.record(.account, id: "a1") != nil)
        #expect(try store.state().lastSyncedAt == nil)
        #expect(engine.backoff == .seconds(2))
    }

    @Test func confirmedTransactionSettlesAfterTheNextFullPull() async throws {
        try writer.create(Fixtures.transaction("t1", amount: -100), body: .object([:]))
        api.setReply(
            .json(
                String(
                    decoding: try JSONCoding.makeEncoder().encode(Fixtures.transaction("t1", amount: -100)),
                    as: UTF8.self)), for: "POST transactions")
        api.setReply(try Self.page(accounts: [Fixtures.account("acc-1", balance: 999_900)], cursor: 2), for: "sync/changes")

        await engine.syncNow()

        let record = try #require(try store.record(.transaction, id: "t1"))
        #expect(record.balancePending == false)
        #expect(record.balanceBase == nil)
    }

    @Test func confirmedDeleteIsPurgedAfterSettling() async throws {
        try Fixtures.seed(store, [Fixtures.transaction("t1")])
        try writer.delete(.transaction, id: "t1")
        api.setReply(.json(#"{"message":"deleted"}"#), for: "DELETE transactions/t1")
        api.setReply(try Self.page(cursor: 1), for: "sync/changes")

        await engine.syncNow()

        #expect(try store.record(.transaction, id: "t1") == nil)
    }

    @Test func unconfirmedChangeStaysPending() async throws {
        try writer.create(Fixtures.transaction("t1"), body: .object([:]))
        api.setReply(.failure(.server(status: 422, message: "bad")), for: "POST transactions")
        api.setReply(try Self.page(cursor: 1), for: "sync/changes")

        await engine.syncNow()

        #expect(try #require(try store.record(.transaction, id: "t1")).balancePending)
    }

    @Test func pullClearsLocalDeletionFlagWhenServerRowReturns() async throws {
        try Fixtures.seed(store, [Fixtures.account("a1")])
        try #require(try store.record(.account, id: "a1")).deletedLocally = true
        try store.save()
        api.setReply(try Self.page(accounts: [Fixtures.account("a1")], cursor: 1), for: "sync/changes")

        await engine.syncNow()

        #expect(try #require(try store.record(.account, id: "a1")).deletedLocally == false)
    }

    private func confirmTransaction(amount: Decimal) throws {
        let transaction = Fixtures.transaction("t1", amount: amount)
        try writer.create(transaction, body: .object([:]))
        api.setReply(
            .json(String(decoding: try JSONCoding.makeEncoder().encode(transaction), as: UTF8.self)),
            for: "POST transactions")
    }

    private func shownBalance(_ id: String) throws -> Decimal? {
        let reader = LocalReader(store: store)
        return AccountBalances.current(try reader.all(AccountDTO.self), pending: try reader.pendingEffects())[id]
    }

    @Test func pullRebasesBalanceOfAccountWithFailedEdit() async throws {
        try Fixtures.seed(store, [Fixtures.account("acc-1", balance: 1_000_000, initialBalance: 500_000)])
        try AccountRepository(store: store, writer: writer).update("acc-1", .init(name: "Mine"))
        api.setReply(.failure(.server(status: 400, message: "nope")), for: "PATCH accounts/acc-1")
        try confirmTransaction(amount: -100)
        api.setReply(
            try Self.page(
                accounts: [Fixtures.account("acc-1", balance: 999_900, initialBalance: 500_000)],
                cursor: 2), for: "sync/changes")

        await engine.syncNow()

        let account = try #require(try store.record(.account, id: "acc-1")).decoded(AccountDTO.self)
        #expect(account.name == "Mine")
        #expect(account.balance == 999_900)
        #expect(account.initialBalance == 500_000)
        #expect(try shownBalance("acc-1") == 999_900)
        #expect(try store.changes().map(\.changeStatus) == [.failed])
    }

    @Test func pullRebaseKeepsPendingStartingBalanceDelta() async throws {
        try Fixtures.seed(store, [Fixtures.account("acc-1", balance: 1_000_000, initialBalance: 500_000)])
        try AccountRepository(store: store, writer: writer).update("acc-1", .init(initialBalance: 600_000))
        api.setReply(.failure(.server(status: 400, message: "nope")), for: "PATCH accounts/acc-1")
        try confirmTransaction(amount: -100)
        api.setReply(
            try Self.page(
                accounts: [Fixtures.account("acc-1", balance: 999_900, initialBalance: 500_000)],
                cursor: 2), for: "sync/changes")

        await engine.syncNow()

        let account = try #require(try store.record(.account, id: "acc-1")).decoded(AccountDTO.self)
        #expect(account.balance == 1_099_900)
        #expect(account.initialBalance == 600_000)
        #expect(try shownBalance("acc-1") == 1_099_900)
    }

    @Test func pullRebaseUsesServerBalanceWhenBothStartingBalancesAreUnknown() async throws {
        try Fixtures.seed(store, [Fixtures.account("acc-1", balance: 1_000_000)])
        try AccountRepository(store: store, writer: writer).update("acc-1", .init(name: "Mine"))
        api.setReply(.failure(.server(status: 400, message: "nope")), for: "PATCH accounts/acc-1")
        try confirmTransaction(amount: -100)
        api.setReply(
            try Self.page(accounts: [Fixtures.account("acc-1", balance: 999_900)], cursor: 2),
            for: "sync/changes")

        await engine.syncNow()

        let account = try #require(try store.record(.account, id: "acc-1")).decoded(AccountDTO.self)
        #expect(account.balance == 999_900)
        #expect(account.initialBalance == nil)
    }

    @Test func pullRebaseIgnoresUnknownLocalStartingBalance() async throws {
        try Fixtures.seed(store, [Fixtures.account("acc-1", balance: 1_000_000)])
        try AccountRepository(store: store, writer: writer).update("acc-1", .init(name: "Mine"))
        api.setReply(.failure(.server(status: 400, message: "nope")), for: "PATCH accounts/acc-1")
        try confirmTransaction(amount: -100)
        api.setReply(
            try Self.page(
                accounts: [Fixtures.account("acc-1", balance: 999_900, initialBalance: 500_000)],
                cursor: 2), for: "sync/changes")

        await engine.syncNow()

        let account = try #require(try store.record(.account, id: "acc-1")).decoded(AccountDTO.self)
        #expect(account.balance == 999_900)
        #expect(account.initialBalance == nil)
    }

    @Test func pullRebaseIgnoresUnknownServerStartingBalance() async throws {
        try Fixtures.seed(store, [Fixtures.account("acc-1", balance: 1_000_000, initialBalance: 500_000)])
        try AccountRepository(store: store, writer: writer).update("acc-1", .init(name: "Mine"))
        api.setReply(.failure(.server(status: 400, message: "nope")), for: "PATCH accounts/acc-1")
        try confirmTransaction(amount: -100)
        api.setReply(
            try Self.page(accounts: [Fixtures.account("acc-1", balance: 999_900)], cursor: 2),
            for: "sync/changes")

        await engine.syncNow()

        let account = try #require(try store.record(.account, id: "acc-1")).decoded(AccountDTO.self)
        #expect(account.balance == 999_900)
        #expect(account.initialBalance == 500_000)
    }
}
