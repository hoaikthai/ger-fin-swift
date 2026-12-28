import Foundation
import Testing

@testable import GerFin

@MainActor
struct DashboardViewModelTests {
    let api = StubAPIClient()
    let store: LocalStore
    let writer: ChangeWriter
    let network = FixedNetworkMonitor(isOnline: true)
    let engine: SyncEngine
    let session = SessionStore(tokenStore: InMemoryTokenStore(token: "tok"))
    let model: DashboardViewModel
    let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }()

    init() throws {
        store = try Fixtures.store()
        writer = ChangeWriter(store: store)
        engine = SyncEngine(
            store: store, api: api, network: network, defaults: Fixtures.syncDefaults(),
            sleep: { _ in throw CancellationError() })
        api.setReply(.json(SyncEnginePushTests.emptyFeed), for: "sync/changes")
        api.setReply(.json("[]"), for: "currencies/rates")
        model = DashboardViewModel(
            reader: LocalReader(store: store), engine: engine,
            coordinator: SessionCoordinator(api: api, session: session, store: store),
            now: { Fixtures.date("2026-10-09T12:00:00Z") }, calendar: calendar)
    }

    private func seedSyncedData() throws {
        try Fixtures.seed(
            store,
            [
                Fixtures.settings(baseCurrency: "VND"),
                Fixtures.account("acc-1", balance: 10_000_000),
                Fixtures.category("cat-1", name: "Food"),
                Fixtures.budget(amount: 3_000_000),
                Fixtures.transaction("t-old", amount: -1_000_000, date: "2026-10-02T09:00:00Z"),
                Fixtures.transaction("t-salary", amount: 5_000_000, date: "2026-10-03T09:00:00Z"),
            ])
        try store.state().lastSyncedAt = Fixtures.date("2026-10-09T08:00:00Z")
        try store.save()
    }

    private var content: DashboardContent? {
        if case .ready(let content) = model.state { content } else { nil }
    }

    @Test func settingUpBeforeTheFirstSync() {
        model.reload()
        #expect(model.state == .settingUp)
    }

    @Test func unavailableWhenOfflineAndNeverSynced() async {
        network.isOnline = false
        await model.refresh()
        #expect(model.state == .unavailableOffline)
    }

    @Test func readyContentComesFromLocalData() throws {
        try seedSyncedData()

        model.reload()

        let content = try #require(content)
        #expect(content.baseCurrency == "VND")
        #expect(content.netWorth == Figure(amount: 10_000_000, isApproximate: false))
        #expect(content.cashFlow == CashFlowFigure(income: 5_000_000, expense: -1_000_000, isApproximate: false))
        #expect(content.budgetLeft?.left == 2_000_000)
        #expect(content.budgetLeft?.total == 3_000_000)
        #expect(content.budgetLeft?.currency == "VND")
        #expect(content.budgetLeft?.isApproximate == false)
        #expect(content.recent.map(\.id) == ["t-salary", "t-old"])
        #expect(content.recent.first?.categoryName == "Food")
        #expect(content.recent.first?.currency == "VND")
        #expect(content.insights.monthToDate == 1_000_000)
        #expect(content.pendingCount == 0)
    }

    @Test func localWriteShowsUpImmediatelyWithPendingMarker() throws {
        try seedSyncedData()
        let repository = TransactionRepository(store: store, writer: writer, makeId: { "t-new" })
        try repository.create(
            type: .expense, amount: -200_000, description: "Dinner", categoryId: "cat-1",
            accountId: "acc-1", date: Fixtures.date("2026-10-09T10:00:00Z"))

        model.reload()

        let content = try #require(content)
        #expect(content.netWorth.amount == 9_800_000)
        #expect(content.recent.first?.id == "t-new")
        #expect(content.recent.first?.status == .pending)
        #expect(content.pendingCount == 1)
        #expect(content.budgetLeft?.left == 1_800_000)
    }

    @Test func insightsUseOnlyMonthlyOverall() throws {
        try Fixtures.seed(
            store,
            [
                Fixtures.settings(baseCurrency: "VND"),
                Fixtures.account("acc-1", balance: 10_000_000),
                Fixtures.category("cat-1", name: "Food"),
                Fixtures.budget(amount: 12_000_000, periodType: "yearly", start: "2026-01-01T00:00:00Z", end: "2026-12-31T00:00:00Z"),
                Fixtures.transaction("t-old", amount: -1_000_000, date: "2026-10-02T09:00:00Z"),
            ])
        try store.state().lastSyncedAt = Fixtures.date("2026-10-09T08:00:00Z")
        try store.save()

        model.reload()

        let content = try #require(content)
        #expect(content.budgetLeft?.total == 12_000_000)
        #expect(content.budgetLeft?.left == 11_000_000)
        #expect(content.insights.projection != nil)
        #expect(content.insights.projection?.budget == nil)
    }

    @Test func refreshSyncsThenShowsData() async throws {
        try Fixtures.seed(store, [Fixtures.settings(), Fixtures.account("acc-1", balance: 42)])

        await model.refresh()

        #expect(content?.netWorth.amount == 42)
        #expect(model.status.lastSyncedAt != nil)
    }

    @Test func logOutWipesLocalData() async throws {
        try seedSyncedData()
        await model.logOut()
        #expect(try store.records(.account).isEmpty)
        #expect(session.isAuthenticated == false)
    }

    @Test func unsyncedChangesAreReported() async throws {
        try seedSyncedData()
        try writer.create(Fixtures.transaction("t9"), body: .object([:]))
        engine.refreshCounts()
        #expect(model.hasUnsyncedChanges)
    }
}
