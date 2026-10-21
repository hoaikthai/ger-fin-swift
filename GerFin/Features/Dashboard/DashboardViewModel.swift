import Foundation
import Observation

/// Builds the dashboard from local data only; syncing happens in the background (design §7).
@MainActor
@Observable
final class DashboardViewModel {
    static let recentLimit = 5
    /// The API's default base currency.
    static let fallbackCurrency = "USD"

    private(set) var state: DashboardState = .settingUp
    private(set) var errorMessage: String?
    let status: SyncStatus

    @ObservationIgnored private let reader: LocalReader
    @ObservationIgnored private let engine: SyncEngine
    @ObservationIgnored private let coordinator: SessionCoordinator
    @ObservationIgnored private let now: () -> Date
    @ObservationIgnored private let calendar: Calendar

    init(reader: LocalReader, engine: SyncEngine, coordinator: SessionCoordinator,
         now: @escaping () -> Date = Date.init, calendar: Calendar = .current) {
        self.reader = reader
        self.engine = engine
        self.coordinator = coordinator
        self.now = now
        self.calendar = calendar
        status = engine.status
    }

    /// Changes after every local save or pull; the view reloads on change.
    var revision: Int { reader.revision }

    var hasUnsyncedChanges: Bool { status.pendingCount + status.failedCount > 0 }

    func reload() {
        do {
            state = try makeState()
            errorMessage = nil
        } catch {
            errorMessage = String(localized: "errors.unexpected")
        }
    }

    func refresh() async {
        await engine.syncNow()
        reload()
    }

    func dismissError() {
        errorMessage = nil
    }

    func logOut() async {
        do {
            try await coordinator.logOut()
        } catch {
            errorMessage = String(localized: "errors.unexpected")
        }
    }

    private func makeState() throws -> DashboardState {
        guard try reader.lastSyncedAt() != nil else {
            return status.phase == .offline ? .unavailableOffline : .settingUp
        }
        let now = now()
        let baseCurrency = try reader.settings()?.baseCurrency ?? Self.fallbackCurrency
        let figures = DashboardFigures(accounts: try reader.all(AccountDTO.self), baseCurrency: baseCurrency,
                                       rates: try reader.rates())
        let monthStart = calendar.dateInterval(of: .month, for: now)?.start ?? now
        let windowStart = calendar.date(byAdding: .month, value: -(SpendingInsights.monthsShown - 1), to: monthStart) ?? monthStart
        let budget = DashboardFigures.overallBudget(in: try reader.all(BudgetDTO.self), now: now)
        let transactions = try reader.transactions(from: min(windowStart, budget?.periodStart ?? windowStart), to: .distantFuture)
        let categoryNames = Dictionary(try reader.all(CategoryDTO.self).map { ($0.id, $0.name) },
                                       uniquingKeysWith: { first, _ in first })
        let statuses = try reader.rowStatuses()
        let budgetLeft = budget.map { figures.budgetLeft($0, transactions: transactions) }
        let budgetInBase = budgetLeft.flatMap { figures.converter.convert($0.total, from: $0.currency, to: baseCurrency) }

        let recent = try reader.latestTransactions(limit: Self.recentLimit).map { tx in
            TransactionItem(id: tx.id, type: tx.type, amount: tx.amount, description: tx.description,
                            categoryName: categoryNames[tx.categoryId],
                            currency: figures.accountsById[tx.accountId]?.currency ?? baseCurrency,
                            date: tx.transactionDate, status: statuses[tx.id])
        }

        return .ready(DashboardContent(
            baseCurrency: baseCurrency,
            netWorth: figures.netWorth(pending: try reader.pendingEffects()),
            cashFlow: figures.cashFlow(transactions, from: monthStart, through: now),
            budgetLeft: budgetLeft,
            recent: recent,
            insights: SpendingInsights.make(transactions: transactions, categoryNames: categoryNames,
                                            accounts: figures.accountsById, baseCurrency: baseCurrency,
                                            converter: figures.converter, overallBudget: budgetInBase,
                                            now: now, calendar: calendar),
            pendingCount: statuses.values.filter { $0 == .pending }.count
        ))
    }
}
