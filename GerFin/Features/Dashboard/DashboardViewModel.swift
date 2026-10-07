import Foundation
import Observation

@MainActor
@Observable
final class DashboardViewModel {
    static let recentLimit = 5

    private(set) var netWorth: LoadState<NetWorth> = .idle
    private(set) var cashFlow: LoadState<CashFlow> = .idle
    private(set) var budgetLeft: LoadState<BudgetLeft?> = .idle
    private(set) var recentTransactions: LoadState<[Transaction]> = .idle

    @ObservationIgnored private let api: any APIClient
    @ObservationIgnored private let session: SessionStore

    init(api: any APIClient, session: SessionStore) {
        self.api = api
        self.session = session
    }

    /// Cash flow has no currency field, so amounts use the net-worth base currency.
    var baseCurrency: String { netWorth.value?.baseCurrency ?? "VND" }

    func load() async {
        async let netWorthLoad: Void = loadNetWorth()
        async let cashFlowLoad: Void = loadCashFlow()
        async let budgetLoad: Void = loadBudgetLeft()
        async let transactionsLoad: Void = loadRecentTransactions()
        _ = await (netWorthLoad, cashFlowLoad, budgetLoad, transactionsLoad)
    }

    func loadNetWorth() async {
        await fetch(\.netWorth) { [api] in try await api.send(Endpoints.netWorth()) }
    }

    func loadCashFlow() async {
        await fetch(\.cashFlow) { [api] in try await api.send(Endpoints.cashFlow()) }
    }

    func loadBudgetLeft() async {
        await fetch(\.budgetLeft) { [api] in
            let budgets = try await api.send(Endpoints.budgets())
            guard let overall = budgets.first(where: \.isOverallMonthly) else { return nil as BudgetLeft? }
            let detail = try await api.send(Endpoints.budget(id: overall.id))
            return BudgetLeft(amount: detail.progress.remaining, currency: detail.currency)
        }
    }

    func loadRecentTransactions() async {
        await fetch(\.recentTransactions) { [api] in
            Array(try await api.send(Endpoints.monthTransactions()).prefix(Self.recentLimit))
        }
    }

    func logout() {
        session.logout()
    }

    private func fetch<Value: Sendable>(
        _ keyPath: ReferenceWritableKeyPath<DashboardViewModel, LoadState<Value>>,
        _ operation: () async throws -> Value
    ) async {
        if self[keyPath: keyPath].value == nil {
            self[keyPath: keyPath] = .loading
        }
        do {
            self[keyPath: keyPath] = .loaded(try await operation())
        } catch let error as APIError {
            self[keyPath: keyPath] = .failed(error.userMessage)
        } catch {
            self[keyPath: keyPath] = .failed(String(localized: "errors.unexpected"))
        }
    }
}
