import Foundation
import Observation

/// Builds the dashboard from local data only; syncing happens in the background (design §7).
@MainActor
@Observable
final class DashboardViewModel {
    static let recentLimit = 5
    /// The API's default base currency.
    static let fallbackCurrency = "USD"
    static let appearSyncInterval: TimeInterval = 60

    private(set) var state: DashboardState = .settingUp
    private(set) var errorMessage: String?
    let status: SyncStatus

    @ObservationIgnored private let reader: LocalReader
    @ObservationIgnored private let engine: SyncEngine
    @ObservationIgnored private let coordinator: SessionCoordinator
    @ObservationIgnored private let now: () -> Date
    @ObservationIgnored private let calendar: Calendar
    @ObservationIgnored private var loadedRevision: Int?
    @ObservationIgnored private var loadedPhase: SyncStatus.Phase?
    @ObservationIgnored private var isVisible = false

    init(
        reader: LocalReader, engine: SyncEngine, coordinator: SessionCoordinator,
        now: @escaping () -> Date = Date.init, calendar: Calendar = .current
    ) {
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
            let revision = reader.revision
            let phase = status.phase
            state = try makeState()
            loadedRevision = revision
            loadedPhase = phase
            errorMessage = nil
        } catch {
            errorMessage = String(localized: "errors.unexpected")
        }
    }

    func appear() async {
        isVisible = true
        if loadedRevision != reader.revision || loadedPhase != status.phase { reload() }
        guard shouldSyncOnAppear else { return }
        await refresh()
    }

    func disappear() {
        isVisible = false
    }

    func revisionChanged() {
        guard isVisible, status.phase != .syncing else { return }
        reload()
    }

    func phaseChanged() {
        guard isVisible, status.phase != .syncing else { return }
        reload()
    }

    private var shouldSyncOnAppear: Bool {
        guard let lastSyncedAt = try? reader.lastSyncedAt() else { return true }
        return now().timeIntervalSince(lastSyncedAt) >= Self.appearSyncInterval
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
        let figures = DashboardFigures(
            accounts: try reader.all(AccountDTO.self), baseCurrency: baseCurrency,
            rates: try reader.rates())
        let monthStart = calendar.dateInterval(of: .month, for: now)?.start ?? now
        let windowStart = calendar.date(byAdding: .month, value: -(SpendingInsights.monthsShown - 1), to: monthStart) ?? monthStart
        let budgets = try reader.all(BudgetDTO.self)
        let leftBudget = DashboardFigures.overallBudget(in: budgets, now: now)
        let insightsBudget = DashboardFigures.overallMonthlyBudget(in: budgets, now: now)
        let earliestStart = [windowStart, leftBudget?.periodStart, insightsBudget?.periodStart].compactMap { $0 }.min() ?? windowStart
        let transactions = try reader.transactions(from: earliestStart, to: .distantFuture)
        let categories = try reader.all(CategoryDTO.self)
        let categoryNames = Dictionary(categories.map { ($0.id, $0.name) }, uniquingKeysWith: { first, _ in first })
        let statuses = try reader.rowStatuses()
        let templates = try reader.all(RecurringTransactionDTO.self)
        let budgetLeft = leftBudget.map {
            figures.progress($0, transactions: transactions, categories: categories, templates: templates, now: now)
        }
        let budgetInBase = insightsBudget.flatMap {
            figures.converter.convert($0.amount + $0.carriedOver, from: $0.currency, to: baseCurrency)
        }

        let currencies = figures.accountsById.mapValues(\.currency)
        let labels = CategoryLabels(categories)
        let recent = try reader.latestTransactions(limit: Self.recentLimit).map { tx in
            TransactionItem(
                tx, labels: labels, currencies: currencies,
                fallbackCurrency: baseCurrency, status: statuses[tx.id])
        }

        return .ready(
            DashboardContent(
                baseCurrency: baseCurrency,
                netWorth: figures.netWorth(pending: try reader.pendingEffects()),
                cashFlow: figures.cashFlow(transactions, from: monthStart, through: now),
                budgetLeft: budgetLeft,
                recent: recent,
                insights: SpendingInsights.make(
                    transactions: transactions, categoryNames: categoryNames,
                    accounts: figures.accountsById, baseCurrency: baseCurrency,
                    converter: figures.converter, overallBudget: budgetInBase,
                    now: now, calendar: calendar),
                pendingCount: statuses.values.filter { $0 == .pending }.count
            ))
    }
}
