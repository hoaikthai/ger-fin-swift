import Foundation
import Testing
@testable import GerFin

@MainActor
struct DashboardViewModelTests {
    private let api: StubAPIClient
    private let session: SessionStore
    private let model: DashboardViewModel

    init() {
        let api = StubAPIClient()
        let session = SessionStore(tokenStore: InMemoryTokenStore(token: "tok"))
        self.api = api
        self.session = session
        self.model = DashboardViewModel(api: api, session: session)
    }

    private func requestCount(_ path: String) -> Int {
        api.requests.filter { $0.path == path }.count
    }

    @Test func startsIdleWithVNDDefault() {
        #expect(model.netWorth == .idle)
        #expect(model.recentTransactions.isPlaceholder)
        #expect(model.baseCurrency == "VND")
    }

    @Test func loadsEveryCard() async {
        await model.load()

        #expect(model.netWorth == .loaded(NetWorth(total: 25_430_000, baseCurrency: "VND")))
        #expect(model.cashFlow.value?.actual == CashFlowSummary(income: 8_500_000, expense: -6_200_000, net: 2_300_000))
        #expect(model.budgetLeft == .loaded(BudgetLeft(amount: 1_800_000, currency: "VND")))
        #expect(model.recentTransactions.value?.map(\.id) == ["t1", "t2", "t3", "t4", "t5"])
    }

    @Test func baseCurrencyComesFromNetWorth() async {
        api.setReply(.json(#"{"total":10,"baseCurrency":"USD","accounts":[]}"#), for: "reports/net-worth")
        await model.loadNetWorth()
        #expect(model.baseCurrency == "USD")
    }

    @Test func keepsOnlyFiveNewestTransactions() async {
        let rows = (1...7).map {
            #"{"id":"n\#($0)","type":"expense","amount":1,"description":"x","transactionDate":"2026-10-0\#($0)T00:00:00Z","baseCurrency":"VND"}"#
        }
        api.setReply(.json("[" + rows.joined(separator: ",") + "]"), for: "transactions")

        await model.loadRecentTransactions()

        #expect(model.recentTransactions.value?.map(\.id) == ["n1", "n2", "n3", "n4", "n5"])
    }

    @Test func oneFailingCardDoesNotAffectOthers() async {
        api.setReply(.failure(.server(status: 500, message: "boom")), for: "reports/net-worth")

        await model.load()

        #expect(model.netWorth == .failed("boom"))
        #expect(model.cashFlow.value != nil)
        #expect(model.budgetLeft.value != nil)
        #expect(model.recentTransactions.value != nil)
    }

    @Test func noOverallBudgetLoadsNilWithoutDetailRequest() async {
        api.setReply(.json(#"[{"id":"b9","categoryId":"c1","periodType":"monthly","isActive":true}]"#), for: "budgets")

        await model.loadBudgetLeft()

        #expect(model.budgetLeft == .loaded(nil))
        #expect(requestCount("budgets/b9") == 0)
    }

    @Test func budgetDetailFailureFailsBudgetCard() async {
        api.setReply(.failure(.network(.notConnectedToInternet)), for: "budgets/b1")

        await model.loadBudgetLeft()

        #expect(model.budgetLeft == .failed("Connection error. Please check your internet connection."))
    }

    @Test func retryReloadsOnlyThatCard() async {
        api.setReply(.failure(.server(status: 500, message: "boom")), for: "reports/net-worth")
        await model.load()
        api.setReply(.json(#"{"total":1,"baseCurrency":"VND","accounts":[]}"#), for: "reports/net-worth")

        await model.loadNetWorth()

        #expect(model.netWorth == .loaded(NetWorth(total: 1, baseCurrency: "VND")))
        #expect(requestCount("reports/net-worth") == 2)
        #expect(requestCount("reports/cash-flow") == 1)
        #expect(requestCount("transactions") == 1)
    }

    @Test func refreshKeepsLoadedValueVisibleUntilReplaced() async {
        await model.load()
        await model.load()
        #expect(model.netWorth.isPlaceholder == false)
        #expect(model.netWorth.value != nil)
    }

    @Test func logoutClearsSession() {
        model.logout()
        #expect(session.isAuthenticated == false)
    }
}
