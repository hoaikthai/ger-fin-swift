import Foundation
import Testing

@testable import GerFin

@MainActor
struct MoreViewModelTests {
    let api = StubAPIClient()
    let store: LocalStore
    let writer: ChangeWriter
    let engine: SyncEngine
    let session = SessionStore(tokenStore: InMemoryTokenStore(token: "tok"))
    let model: MoreViewModel

    init() throws {
        store = try Fixtures.store()
        writer = ChangeWriter(store: store)
        engine = SyncEngine(
            store: store, api: api, network: FixedNetworkMonitor(isOnline: true),
            defaults: Fixtures.syncDefaults(), sleep: { _ in throw CancellationError() })
        model = MoreViewModel(
            reader: LocalReader(store: store), engine: engine,
            coordinator: SessionCoordinator(api: api, session: session, store: store))
    }

    @Test func summaryCountsActiveAccountsAndSumsNetWorth() throws {
        try Fixtures.seed(
            store,
            [
                Fixtures.settings(baseCurrency: "VND"),
                Fixtures.account("a", balance: 100),
                Fixtures.account("b", balance: 250),
                Fixtures.account("c", balance: 999, isActive: false),
            ])

        model.reload()

        #expect(model.activeAccountCount == 2)
        #expect(model.netWorth?.amount == 350)
        #expect(model.baseCurrency == "VND")
        let amount = Formatters.currency(350, code: "VND")
        #expect(model.accountsSummary() == String(localized: "more.accountsSummary \(amount) \(2)"))
        let masked = BalanceCard.maskedText
        #expect(model.accountsSummary(hidesBalance: true) == String(localized: "more.accountsSummary \(masked) \(2)"))
    }

    @Test func summaryIsNilBeforeAnyData() {
        model.reload()
        #expect(model.accountsSummary() == nil)
    }

    @Test func fallsBackToDashboardCurrencyWithoutSettings() throws {
        try Fixtures.seed(store, [Fixtures.account("a", balance: 100)])

        model.reload()

        #expect(model.baseCurrency == DashboardViewModel.fallbackCurrency)
        #expect(model.accountsSummary() != nil)
    }

    @Test func reloadsOnRevisionOnlyWhileVisible() throws {
        try Fixtures.seed(store, [Fixtures.settings(), Fixtures.account("a", balance: 100)])
        model.appear()
        #expect(model.activeAccountCount == 1)

        model.disappear()
        try Fixtures.seed(store, [Fixtures.account("b", balance: 5)])
        model.revisionChanged()
        #expect(model.activeAccountCount == 1)

        model.appear()
        #expect(model.activeAccountCount == 2)
    }

    @Test func pendingTransactionsAdjustNetWorth() throws {
        try Fixtures.seed(store, [Fixtures.settings(baseCurrency: "VND"), Fixtures.account("a", balance: 100)])
        try writer.create(Fixtures.transaction("t1", amount: -30, account: "a"), body: .object([:]))

        model.reload()

        #expect(model.netWorth?.amount == 70)
    }

    @Test func logOutWipesLocalData() async throws {
        try Fixtures.seed(store, [Fixtures.settings(), Fixtures.account("a")])
        await model.logOut()
        #expect(try store.records(.account).isEmpty)
        #expect(session.isAuthenticated == false)
    }

    @Test func unsyncedChangesAreReported() throws {
        try Fixtures.seed(store, [Fixtures.settings(), Fixtures.account("a")])
        #expect(model.hasUnsyncedChanges == false)
        try writer.create(Fixtures.transaction("t9"), body: .object([:]))
        engine.refreshCounts()
        #expect(model.hasUnsyncedChanges)
    }
}
