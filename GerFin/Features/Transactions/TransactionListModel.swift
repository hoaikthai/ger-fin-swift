import Foundation
import Observation

@MainActor
@Observable
final class TransactionListModel {
    private(set) var month: Date
    private(set) var sections: [DaySection] = []
    private(set) var errorMessage: String?
    private(set) var chips: [AccountChip] = []
    private(set) var selectedAccountId: String?
    private(set) var selectedBalance: AccountBalance?

    @ObservationIgnored private let reader: LocalReader
    @ObservationIgnored private var loadedRevision: Int?
    @ObservationIgnored private var isVisible = false
    @ObservationIgnored private let repository: TransactionRepository
    @ObservationIgnored private let now: () -> Date
    @ObservationIgnored private let calendar: Calendar

    init(
        reader: LocalReader, repository: TransactionRepository,
        now: @escaping () -> Date = Date.init, calendar: Calendar = .current
    ) {
        self.reader = reader
        self.repository = repository
        self.now = now
        self.calendar = calendar
        month = Self.monthStart(of: now(), calendar: calendar)
    }

    var canGoForward: Bool { month < Self.monthStart(of: now(), calendar: calendar) }

    var currentMonth: Date { Self.monthStart(of: now(), calendar: calendar) }

    var oldestMonth: Date {
        guard let oldest = try? reader.oldestTransactionDate() else { return currentMonth }
        return min(Self.monthStart(of: oldest, calendar: calendar), currentMonth)
    }

    var revision: Int { reader.revision }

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
            let snapshot = try makeSnapshot()
            sections = snapshot.sections
            if chips != snapshot.chips { chips = snapshot.chips }
            if selectedAccountId != snapshot.selectedAccountId { selectedAccountId = snapshot.selectedAccountId }
            if selectedBalance != snapshot.selectedBalance { selectedBalance = snapshot.selectedBalance }
            loadedRevision = revision
            errorMessage = nil
        } catch {
            errorMessage = String(localized: "errors.unexpected")
        }
    }

    func previousMonth() {
        shiftMonth(by: -1)
    }

    func nextMonth() {
        guard canGoForward else { return }
        shiftMonth(by: 1)
    }

    func show(month target: Date) {
        month = min(Self.monthStart(of: target, calendar: calendar), currentMonth)
        reload()
    }

    func select(account id: String?) {
        selectedAccountId = id
        reload()
    }

    func delete(_ id: String) {
        do {
            try repository.delete(id)
            reload()
        } catch {
            errorMessage = TransactionFormModel.message(for: error)
        }
    }

    private func shiftMonth(by value: Int) {
        month = calendar.date(byAdding: .month, value: value, to: month) ?? month
        reload()
    }

    private static func monthStart(of date: Date, calendar: Calendar) -> Date {
        calendar.dateInterval(of: .month, for: date)?.start ?? date
    }

    private struct Snapshot {
        let sections: [DaySection]
        let chips: [AccountChip]
        let selectedAccountId: String?
        let selectedBalance: AccountBalance?
    }

    private func makeSnapshot() throws -> Snapshot {
        let end = calendar.date(byAdding: .month, value: 1, to: month) ?? month
        let baseCurrency = try reader.settings()?.baseCurrency ?? DashboardViewModel.fallbackCurrency
        let labels = CategoryLabels(try reader.all(CategoryDTO.self))
        let accounts = try reader.all(AccountDTO.self).sortedByName()
        let currencies = Dictionary(
            accounts.map { ($0.id, $0.currency) }, uniquingKeysWith: { first, _ in first })
        let activeAccounts = accounts.filter(\.isActive)
        let newChips =
            activeAccounts.count >= 2
            ? activeAccounts.map { AccountChip(id: $0.id, icon: EmojiIcon.account($0), name: $0.name) } : []
        let selected = selectedAccountId.flatMap { id in newChips.contains { $0.id == id } ? id : nil }
        let newBalance = try balance(of: selected, in: accounts)
        let badges =
            selected == nil && accounts.count >= 2
            ? Dictionary(
                accounts.map { ($0.id, AccountBadge(icon: EmojiIcon.account($0), name: $0.name)) },
                uniquingKeysWith: { first, _ in first })
            : [:]
        let statuses = try reader.rowStatuses()
        let items = try reader.transactions(from: month, to: end)
            .filter { selected == nil || $0.accountId == selected }
            .map { tx in
                TransactionItem(
                    tx, labels: labels, currencies: currencies,
                    fallbackCurrency: baseCurrency, status: statuses[tx.id],
                    accountBadge: badges[tx.accountId])
            }
        return Snapshot(
            sections: DaySection.group(items, calendar: calendar), chips: newChips,
            selectedAccountId: selected, selectedBalance: newBalance)
    }

    private func balance(of id: String?, in accounts: [AccountDTO]) throws -> AccountBalance? {
        guard let id, let account = accounts.first(where: { $0.id == id }) else { return nil }
        let balances = AccountBalances.current(accounts, pending: try reader.pendingEffects())
        return AccountBalance(amount: balances[id, default: account.balance], currency: account.currency)
    }
}
