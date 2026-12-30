import Foundation
import Observation

@MainActor
@Observable
final class ReportsModel {
    static let groupsSubcategoriesKey = "reports.groupsSubcategories"

    private(set) var period: ReportPeriod
    var type: TransactionType = .expense {
        didSet { if type != oldValue { load() } }
    }
    var trendSize: TrendSize = .short {
        didSet { if trendSize != oldValue { load() } }
    }
    var groupsSubcategories: Bool {
        didSet {
            guard groupsSubcategories != oldValue else { return }
            defaults.set(groupsSubcategories, forKey: Self.groupsSubcategoriesKey)
            load()
        }
    }
    private(set) var overview: ReportOverview?
    private(set) var baseCurrency = DashboardViewModel.fallbackCurrency
    private(set) var errorMessage: String?
    let calendar: Calendar

    @ObservationIgnored private let reader: LocalReader
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let clock: () -> Date

    init(
        reader: LocalReader, defaults: UserDefaults = .standard, now: @escaping () -> Date = Date.init,
        calendar: Calendar? = nil
    ) {
        let calendar = calendar ?? reader.appCalendar()
        self.reader = reader
        self.defaults = defaults
        clock = now
        self.calendar = calendar
        period = .current(.month, now: now(), calendar: calendar)
        groupsSubcategories = defaults.object(forKey: Self.groupsSubcategoriesKey) as? Bool ?? true
    }

    var now: Date { clock() }

    var oldestDate: Date { (try? reader.oldestTransactionDate()) ?? now }

    var canShowNext: Bool { period.hasNext(now: now, calendar: calendar) }

    var revision: Int { reader.revision }

    func load() {
        do {
            let now = now
            let baseCurrency = try reader.settings()?.baseCurrency ?? DashboardViewModel.fallbackCurrency
            let figures = DashboardFigures(
                accounts: try reader.all(AccountDTO.self), baseCurrency: baseCurrency, rates: try reader.rates())
            let buckets = ReportBuckets.make(for: period, size: trendSize, calendar: calendar)
            let figureRange = period.figureRange(now: now, calendar: calendar)
            let comparison = period.comparisonRange(now: now, calendar: calendar)
            let start = min(buckets.earliestStart, comparison.lowerBound, figureRange.lowerBound)
            let transactions = try reader.transactions(from: start, to: figureRange.upperBound)
            overview = ReportBuilder.overview(
                ReportInput(
                    transactions: transactions, categories: try reader.all(CategoryDTO.self),
                    accounts: figures.accountsById, baseCurrency: baseCurrency, converter: figures.converter,
                    type: type, groupsSubcategories: groupsSubcategories, period: period, trendSize: trendSize,
                    now: now, calendar: calendar))
            self.baseCurrency = baseCurrency
            errorMessage = nil
        } catch {
            errorMessage = String(localized: "errors.unexpected")
        }
    }

    func select(_ period: ReportPeriod) {
        let resetsSize = period.kind != self.period.kind && trendSize != .short
        self.period = period
        if resetsSize {
            trendSize = .short
        } else {
            load()
        }
    }

    func showPrevious() {
        select(period.previous(calendar: calendar))
    }

    func showNext() {
        guard canShowNext else { return }
        select(period.next(now: now, calendar: calendar))
    }

    func dismissError() {
        errorMessage = nil
    }

    func revisionChanged() {
        load()
    }

    func selection(for key: String) -> ReportSelection {
        ReportSelection(
            key: key, period: period, type: type, groupsSubcategories: groupsSubcategories, trendSize: trendSize)
    }
}
