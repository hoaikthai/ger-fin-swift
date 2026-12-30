import Foundation
import Observation

@MainActor
@Observable
final class BudgetListModel {
    private(set) var sections: [BudgetSection] = []
    private(set) var errorMessage: String?

    @ObservationIgnored private let reader: LocalReader
    @ObservationIgnored private var loadedRevision: Int?
    @ObservationIgnored private var isVisible = false
    @ObservationIgnored private let now: () -> Date

    init(reader: LocalReader, now: @escaping () -> Date = Date.init) {
        self.reader = reader
        self.now = now
    }

    var revision: Int { reader.revision }
    var isEmpty: Bool { sections.isEmpty }

    func appear() {
        isVisible = true
        guard loadedRevision != reader.revision else { return }
        load()
    }

    func disappear() {
        isVisible = false
    }

    func revisionChanged() {
        guard isVisible else { return }
        load()
    }

    func load() {
        do {
            let revision = reader.revision
            sections = try makeSections()
            loadedRevision = revision
            errorMessage = nil
        } catch {
            errorMessage = String(localized: "errors.unexpected")
        }
    }

    func dismissError() {
        errorMessage = nil
    }

    private func makeSections() throws -> [BudgetSection] {
        let now = now()
        let series = BudgetSeries.make(from: try reader.all(BudgetDTO.self), now: now)
        let categories = try reader.all(CategoryDTO.self)
        let categoryNames = Dictionary(categories.map { ($0.id, $0.name) }, uniquingKeysWith: { first, _ in first })
        let current = series.filter { $0.status == .current }

        var progressById: [String: BudgetProgress] = [:]
        if let earliest = current.map(\.latest.periodStart).min() {
            let baseCurrency = try reader.settings()?.baseCurrency ?? DashboardViewModel.fallbackCurrency
            let figures = DashboardFigures(
                accounts: try reader.all(AccountDTO.self), baseCurrency: baseCurrency,
                rates: try reader.rates())
            let transactions = try reader.transactions(from: earliest, to: .distantFuture)
            let templates = try reader.all(RecurringTransactionDTO.self)
            for item in current {
                progressById[item.id] = figures.progress(
                    item.latest, transactions: transactions,
                    categories: categories, templates: templates, now: now)
            }
        }

        func row(_ item: BudgetSeries) -> BudgetRowItem {
            BudgetRowItem(series: item, name: item.name(categoryNames: categoryNames), progress: progressById[item.id])
        }

        let typeOrder = BudgetPeriodType.allCases.map(\.rawValue)
        func typeRank(_ item: BudgetSeries) -> Int {
            typeOrder.firstIndex(of: item.latest.periodType) ?? typeOrder.count
        }

        let ended = series.filter { $0.status == .ended }
            .sorted { $0.latest.periodEnd > $1.latest.periodEnd }
        let open = series.filter { $0.status != .ended }
        let overall = open.filter { $0.latest.categoryId == nil }
            .sorted { typeRank($0) < typeRank($1) }
        let byName: (BudgetSeries, BudgetSeries) -> Bool = {
            row($0).name.localizedStandardCompare(row($1).name) == .orderedAscending
        }

        let all: [(BudgetSectionKind, [BudgetSeries])] = [
            (.overall, overall),
            (
                .monthly,
                open.filter { $0.latest.categoryId != nil && $0.latest.periodType == BudgetPeriodType.monthly.rawValue }.sorted(by: byName)
            ),
            (
                .yearly,
                open.filter { $0.latest.categoryId != nil && $0.latest.periodType == BudgetPeriodType.yearly.rawValue }.sorted(by: byName)
            ),
            (
                .custom,
                open.filter { $0.latest.categoryId != nil && $0.latest.periodType == BudgetPeriodType.custom.rawValue }.sorted(by: byName)
            ),
            (.ended, ended),
        ]
        return all.filter { !$0.1.isEmpty }.map { BudgetSection(kind: $0.0, rows: $0.1.map(row)) }
    }
}
