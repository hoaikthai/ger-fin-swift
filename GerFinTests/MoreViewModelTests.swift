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

    @Test func debtsSummaryConvertsToBaseCurrency() throws {
        try store.setRates(["EUR": 0.5, "VND": 25_000])
        try Fixtures.seed(
            store,
            [
                Fixtures.settings(baseCurrency: "USD"),
                Fixtures.person("p-1"),
                Fixtures.person("p-2", name: "Ben"),
                Fixtures.debtEntry("d-1", person: "p-1", kind: .lent, amount: 10, currency: "EUR"),
                Fixtures.debtEntry("d-2", person: "p-2", kind: .lent, amount: 50_000, currency: "VND"),
                Fixtures.debtEntry("d-3", person: "p-2", kind: .borrowed, amount: 5, currency: "USD"),
            ])

        model.reload()

        let owed = Formatters.currency(22, code: "USD", approximate: false)
        let owe = Formatters.currency(5, code: "USD", approximate: false)
        #expect(model.debtsSummary == String(localized: "debts.summary \(owed) \(owe)"))
    }

    @Test func debtsSummaryMarksUnconvertibleAmountsApproximate() throws {
        try Fixtures.seed(
            store,
            [
                Fixtures.settings(baseCurrency: "USD"),
                Fixtures.person("p-1"),
                Fixtures.debtEntry("d-1", person: "p-1", kind: .lent, amount: 10, currency: "ZZZ"),
                Fixtures.debtEntry("d-2", person: "p-1", kind: .lent, amount: 7, currency: "USD"),
            ])

        model.reload()

        let owed = Formatters.currency(7, code: "USD", approximate: true)
        let owe = Formatters.currency(0, code: "USD", approximate: true)
        #expect(model.debtsSummary == String(localized: "debts.summary \(owed) \(owe)"))
    }

    @Test func debtsSummaryIsNilWithoutEntries() throws {
        try Fixtures.seed(store, [Fixtures.settings(), Fixtures.person("p-1")])
        model.reload()
        #expect(model.debtsSummary == nil)
    }
}
