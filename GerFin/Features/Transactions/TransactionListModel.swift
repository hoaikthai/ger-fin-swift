import Foundation
import Observation

@MainActor
@Observable
final class TransactionListModel {
    private(set) var month: Date
    private(set) var sections: [DaySection] = []
    private(set) var errorMessage: String?

    @ObservationIgnored private let reader: LocalReader
    @ObservationIgnored private let repository: TransactionRepository
    @ObservationIgnored private let now: () -> Date
    @ObservationIgnored private let calendar: Calendar

    init(reader: LocalReader, repository: TransactionRepository,
         now: @escaping () -> Date = Date.init, calendar: Calendar = .current) {
        self.reader = reader
        self.repository = repository
        self.now = now
        self.calendar = calendar
        month = Self.monthStart(of: now(), calendar: calendar)
    }

    var canGoForward: Bool { month < Self.monthStart(of: now(), calendar: calendar) }

    var revision: Int { reader.revision }

    func reload() {
        do {
            sections = try makeSections()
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

    private func makeSections() throws -> [DaySection] {
        let end = calendar.date(byAdding: .month, value: 1, to: month) ?? month
        let baseCurrency = try reader.settings()?.baseCurrency ?? DashboardViewModel.fallbackCurrency
        let categoryNames = Dictionary(try reader.all(CategoryDTO.self).map { ($0.id, $0.name) },
                                       uniquingKeysWith: { first, _ in first })
        let currencies = Dictionary(try reader.all(AccountDTO.self).map { ($0.id, $0.currency) },
                                    uniquingKeysWith: { first, _ in first })
        let statuses = try reader.rowStatuses()
        let items = try reader.transactions(from: month, to: end).map { tx in
            TransactionItem(tx, categoryNames: categoryNames, currencies: currencies,
                            fallbackCurrency: baseCurrency, status: statuses[tx.id])
        }
        let grouped = Dictionary(grouping: items) { calendar.startOfDay(for: $0.date) }
        return grouped.keys.sorted(by: >).map { DaySection(id: $0, items: grouped[$0] ?? []) }
    }
}
