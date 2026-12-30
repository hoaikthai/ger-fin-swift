import Foundation
import Observation

@MainActor
@Observable
final class ReportCategoryModel {
    private(set) var detail: ReportCategoryDetail?
    private(set) var items: [String: TransactionItem] = [:]
    private(set) var baseCurrency = DashboardViewModel.fallbackCurrency
    private(set) var errorMessage: String?
    private(set) var isLoaded = false
    let selection: ReportSelection

    @ObservationIgnored private let reader: LocalReader
    @ObservationIgnored private let clock: () -> Date
    @ObservationIgnored let calendar: Calendar

    init(
        reader: LocalReader, selection: ReportSelection, now: @escaping () -> Date = Date.init,
        calendar: Calendar? = nil
    ) {
        self.reader = reader
        self.selection = selection
        clock = now
        self.calendar = calendar ?? reader.appCalendar()
    }

    var revision: Int { reader.revision }

    func load() {
        do {
            let now = clock()
            let period = selection.period
            let baseCurrency = try reader.settings()?.baseCurrency ?? DashboardViewModel.fallbackCurrency
            let figures = DashboardFigures(
                accounts: try reader.all(AccountDTO.self), baseCurrency: baseCurrency, rates: try reader.rates())
            let size: TrendSize = period.kind == .month ? .long : selection.trendSize
            let buckets = ReportBuckets.make(for: period, size: size, calendar: calendar)
            let figureRange = period.figureRange(now: now, calendar: calendar)
            let comparison = period.comparisonRange(now: now, calendar: calendar)
            let start = min(buckets.earliestStart, comparison.lowerBound, figureRange.lowerBound)
            let transactions = try reader.transactions(from: start, to: figureRange.upperBound)
            let categories = try reader.all(CategoryDTO.self)
            let found = ReportBuilder.detail(
                ReportInput(
                    transactions: transactions, categories: categories, accounts: figures.accountsById,
                    baseCurrency: baseCurrency, converter: figures.converter, type: selection.type,
                    groupsSubcategories: selection.groupsSubcategories, period: period,
                    trendSize: selection.trendSize, now: now, calendar: calendar),
                key: selection.key)
            let labels = CategoryLabels(categories)
            let statuses = try reader.rowStatuses()
            let currencies = figures.accountsById.mapValues(\.currency)
            items = Dictionary(
                (found?.all ?? []).map { tx in
                    (
                        tx.id,
                        TransactionItem(
                            tx, labels: labels, currencies: currencies, fallbackCurrency: baseCurrency,
                            status: statuses[tx.id])
                    )
                }, uniquingKeysWith: { first, _ in first })
            detail = found
            isLoaded = true
            self.baseCurrency = baseCurrency
            errorMessage = nil
        } catch {
            errorMessage = String(localized: "errors.unexpected")
        }
    }

    func dismissError() {
        errorMessage = nil
    }

    func revisionChanged() {
        load()
    }
}
