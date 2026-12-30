import Foundation
import Testing

@testable import GerFin

@MainActor
struct TabAppearTests {
    let api = StubAPIClient()
    let store: LocalStore
    let reader: LocalReader
    let now = Fixtures.date("2026-10-09T12:00:00Z")
    let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }()

    init() throws {
        store = try Fixtures.store()
        reader = LocalReader(store: store)
        api.setReply(.json(SyncEnginePushTests.emptyFeed), for: "sync/changes")
        api.setReply(.json("[]"), for: "currencies/rates")
    }

    private func dashboard() -> DashboardViewModel {
        let engine = SyncEngine(
            store: store, api: api, network: FixedNetworkMonitor(isOnline: true), defaults: Fixtures.syncDefaults(),
            sleep: { _ in throw CancellationError() })
        let session = SessionStore(tokenStore: InMemoryTokenStore(token: "tok"))
        let fixedNow = now
        return DashboardViewModel(
            reader: reader, engine: engine, coordinator: SessionCoordinator(api: api, session: session, store: store),
            now: { fixedNow }, calendar: calendar)
    }

    private var syncRequests: Int { api.requests.filter { $0.path.contains("sync/changes") }.count }

    private func netWorth(_ model: DashboardViewModel) -> Decimal? {
        if case .ready(let content) = model.state { content.netWorth.amount } else { nil }
    }

    private func markSynced(secondsAgo: TimeInterval) throws {
        try Fixtures.seed(store, [Fixtures.settings(), Fixtures.account("acc-1", balance: 42)])
        try store.state().lastSyncedAt = now.addingTimeInterval(-secondsAgo)
        try store.save()
    }

    private func insertWithoutRevision(_ row: any SyncDTO) throws {
        store.context.insert(EntityRecord(table: type(of: row).entity, stored: try StoredRow(row), confirmed: true))
        try store.context.save()
    }

    private func replaceWithoutRevision(_ row: AccountDTO) throws {
        try #require(try store.record(.account, id: row.id)).replaceJSON(try StoredRow(row).json)
        try store.context.save()
    }

    @Test func dashboardAppearSyncsBeforeTheFirstSync() async {
        await dashboard().appear()

        #expect(syncRequests == 1)
    }

    @Test func dashboardAppearSkipsTheSyncAfterARecentSync() async throws {
        try markSynced(secondsAgo: 30)
        let model = dashboard()

        await model.appear()

        #expect(syncRequests == 0)
        #expect(netWorth(model) == 42)
    }

    @Test func dashboardAppearSyncsWhenTheLastSyncIsOld() async throws {
        try markSynced(secondsAgo: 120)

        await dashboard().appear()

        #expect(syncRequests == 1)
    }

    @Test func dashboardAppearSkipsTheReloadWhenNothingChanged() async throws {
        try markSynced(secondsAgo: 30)
        let model = dashboard()
        await model.appear()

        try replaceWithoutRevision(Fixtures.account("acc-1", balance: 99))
        await model.appear()
        #expect(netWorth(model) == 42)

        try Fixtures.seed(store, [Fixtures.category()])
        await model.appear()
        #expect(netWorth(model) == 99)
    }

    @Test func accountListSkipsTheReloadWhenNothingChanged() throws {
        try Fixtures.seed(store, [Fixtures.account("acc-1")])
        let model = AccountListModel(reader: reader)
        model.appear()
        #expect(model.active.count == 1)

        try insertWithoutRevision(Fixtures.account("acc-2"))
        model.appear()
        #expect(model.active.count == 1)

        try Fixtures.seed(store, [Fixtures.account("acc-3")])
        model.appear()
        #expect(model.active.count == 3)
    }

    @Test func transactionListSkipsTheReloadWhenNothingChanged() throws {
        try Fixtures.seed(store, [Fixtures.account(), Fixtures.category(), Fixtures.transaction("t1")])
        let fixedNow = now
        let model = TransactionListModel(
            reader: reader, repository: TransactionRepository(store: store, writer: ChangeWriter(store: store)),
            now: { fixedNow }, calendar: calendar)
        model.appear()
        #expect(model.sections.flatMap(\.items).count == 1)

        try insertWithoutRevision(Fixtures.transaction("t2"))
        model.appear()
        #expect(model.sections.flatMap(\.items).count == 1)

        try Fixtures.seed(store, [Fixtures.transaction("t3")])
        model.appear()
        #expect(model.sections.flatMap(\.items).count == 3)
    }

    @Test func budgetListSkipsTheLoadWhenNothingChanged() throws {
        try Fixtures.seed(store, [Fixtures.category("food", name: "Food"), Fixtures.budget("overall")])
        let fixedNow = now
        let model = BudgetListModel(reader: reader, now: { fixedNow })
        model.appear()
        #expect(model.sections.flatMap(\.rows).count == 1)

        try insertWithoutRevision(Fixtures.budget("b-food", categoryId: "food"))
        model.appear()
        #expect(model.sections.flatMap(\.rows).count == 1)

        try Fixtures.seed(store, [Fixtures.category("gym", name: "Gym")])
        model.appear()
        #expect(model.sections.flatMap(\.rows).count == 2)
    }

    @Test func dashboardWaitsForTheSyncToEndBeforeItReloads() async throws {
        try markSynced(secondsAgo: 30)
        let model = dashboard()
        await model.appear()

        model.status.phase = .syncing
        try replaceWithoutRevision(Fixtures.account("acc-1", balance: 99))
        try Fixtures.seed(store, [Fixtures.category()])
        model.revisionChanged()
        model.phaseChanged()
        #expect(netWorth(model) == 42)

        model.status.phase = .idle
        model.phaseChanged()
        #expect(netWorth(model) == 99)
    }

    @Test func dashboardOffScreenSkipsRevisionReloads() async throws {
        try markSynced(secondsAgo: 30)
        let model = dashboard()
        await model.appear()
        model.disappear()

        try replaceWithoutRevision(Fixtures.account("acc-1", balance: 99))
        try Fixtures.seed(store, [Fixtures.category()])
        model.revisionChanged()
        #expect(netWorth(model) == 42)

        await model.appear()
        #expect(netWorth(model) == 99)
    }

    @Test func listTabsReloadOnRevisionOnlyWhileOnScreen() throws {
        try Fixtures.seed(store, [Fixtures.account("acc-1")])
        let model = AccountListModel(reader: reader)
        model.appear()

        try Fixtures.seed(store, [Fixtures.account("acc-2")])
        model.revisionChanged()
        #expect(model.active.count == 2)

        model.disappear()
        try Fixtures.seed(store, [Fixtures.account("acc-3")])
        model.revisionChanged()
        #expect(model.active.count == 2)

        model.appear()
        #expect(model.active.count == 3)
    }

    @Test func transactionAndBudgetTabsSkipRevisionReloadsOffScreen() throws {
        try Fixtures.seed(
            store,
            [Fixtures.account(), Fixtures.category(), Fixtures.category("food", name: "Food"), Fixtures.budget("overall")])
        let fixedNow = now
        let transactions = TransactionListModel(
            reader: reader, repository: TransactionRepository(store: store, writer: ChangeWriter(store: store)),
            now: { fixedNow }, calendar: calendar)
        let budgets = BudgetListModel(reader: reader, now: { fixedNow })
        transactions.appear()
        budgets.appear()
        transactions.disappear()
        budgets.disappear()

        try Fixtures.seed(store, [Fixtures.transaction("t1"), Fixtures.budget("b-food", categoryId: "food")])
        transactions.revisionChanged()
        budgets.revisionChanged()
        #expect(transactions.sections.isEmpty)
        #expect(budgets.sections.flatMap(\.rows).count == 1)

        transactions.appear()
        budgets.appear()
        #expect(transactions.sections.flatMap(\.items).count == 1)
        #expect(budgets.sections.flatMap(\.rows).count == 2)
    }
}
