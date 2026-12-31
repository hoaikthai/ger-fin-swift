import Foundation
import Observation

@MainActor
@Observable
final class MoreViewModel {
    private(set) var netWorth: Figure?
    private(set) var activeAccountCount = 0
    private(set) var debtsSummary: String?
    private(set) var baseCurrency = DashboardViewModel.fallbackCurrency
    private(set) var errorMessage: String?
    let status: SyncStatus

    @ObservationIgnored private let reader: LocalReader
    @ObservationIgnored private let coordinator: SessionCoordinator
    @ObservationIgnored private var loadedRevision: Int?
    @ObservationIgnored private var isVisible = false

    init(reader: LocalReader, engine: SyncEngine, coordinator: SessionCoordinator) {
        self.reader = reader
        self.coordinator = coordinator
        status = engine.status
    }

    var revision: Int { reader.revision }

    var hasUnsyncedChanges: Bool { status.pendingCount + status.failedCount > 0 }

    func accountsSummary(hidesBalance: Bool = false) -> String? {
        guard let netWorth else { return nil }
        let amount =
            hidesBalance
            ? BalanceCard.maskedText
            : Formatters.currency(netWorth.amount, code: baseCurrency, approximate: netWorth.isApproximate)
        return String(localized: "more.accountsSummary \(amount) \(activeAccountCount)")
    }

    func appear() {
        isVisible = true
        guard loadedRevision != reader.revision else { return }
        reload()
    }

    func disappear() {
        isVisible = false
    }

    func revisionChanged() {
        guard isVisible else { return }
        reload()
    }

    func reload() {
        do {
            let revision = reader.revision
            let accounts = try reader.all(AccountDTO.self)
            debtsSummary = try loadDebtsSummary()
            guard !accounts.isEmpty else {
                netWorth = nil
                activeAccountCount = 0
                loadedRevision = revision
                errorMessage = nil
                return
            }
            baseCurrency = try reader.settings()?.baseCurrency ?? DashboardViewModel.fallbackCurrency
            let figures = DashboardFigures(accounts: accounts, baseCurrency: baseCurrency, rates: try reader.rates())
            netWorth = figures.netWorth(pending: try reader.pendingEffects())
            activeAccountCount = accounts.filter(\.isActive).count
            loadedRevision = revision
            errorMessage = nil
        } catch {
            errorMessage = String(localized: "errors.unexpected")
        }
    }

    private func loadDebtsSummary() throws -> String? {
        let balances = DebtBalances.compute(people: try reader.people(), entries: try reader.debtEntries())
        guard !balances.isEmpty else { return nil }
        let currency = try reader.settings()?.baseCurrency ?? DashboardViewModel.fallbackCurrency
        let converter = CurrencyConverter(rates: try reader.rates())
        var owedToYou = Figure()
        var youOwe = Figure()
        for balance in balances where balance.amount != 0 {
            guard let converted = converter.convert(abs(balance.amount), from: balance.currency, to: currency) else {
                owedToYou.isApproximate = true
                continue
            }
            if balance.amount > 0 { owedToYou.amount += converted } else { youOwe.amount += converted }
        }
        let approximate = owedToYou.isApproximate
        let owed = Formatters.currency(owedToYou.amount, code: currency, approximate: approximate)
        let owe = Formatters.currency(youOwe.amount, code: currency, approximate: approximate)
        return String(localized: "debts.summary \(owed) \(owe)")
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
}
