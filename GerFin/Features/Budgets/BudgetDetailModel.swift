import Foundation
import Observation

@MainActor
@Observable
final class BudgetDetailModel {
    private(set) var name = ""
    private(set) var series: BudgetSeries?
    private(set) var progress: BudgetProgress?
    private(set) var forecast: BudgetForecast?
    private(set) var errorMessage: String?

    let seriesId: String
    @ObservationIgnored private let reader: LocalReader
    @ObservationIgnored private let now: () -> Date

    init(reader: LocalReader, seriesId: String, now: @escaping () -> Date = Date.init) {
        self.reader = reader
        self.seriesId = seriesId
        self.now = now
    }

    var revision: Int { reader.revision }

    func load() {
        do {
            try refresh()
        } catch {
            errorMessage = String(localized: "errors.unexpected")
        }
    }

    private func refresh() throws {
        let now = now()
        guard let found = BudgetSeries.make(from: try reader.all(BudgetDTO.self), now: now).first(where: { $0.id == seriesId })
        else {
            series = nil
            progress = nil
            forecast = nil
            errorMessage = String(localized: "budgets.error.notFound")
            return
        }
        let budget = found.latest
        let categories = try reader.all(CategoryDTO.self)
        let categoryNames = Dictionary(categories.map { ($0.id, $0.name) }, uniquingKeysWith: { first, _ in first })
        let baseCurrency = try reader.settings()?.baseCurrency ?? DashboardViewModel.fallbackCurrency
        let figures = DashboardFigures(
            accounts: try reader.all(AccountDTO.self), baseCurrency: baseCurrency, rates: try reader.rates())
        let transactions = try reader.transactions(from: budget.periodStart, to: .distantFuture)
        let progress = figures.progress(
            budget, transactions: transactions, categories: categories,
            templates: try reader.all(RecurringTransactionDTO.self), now: now)
        series = found
        name = found.name(categoryNames: categoryNames)
        self.progress = progress
        forecast = BudgetForecast.make(
            budget: budget,
            daily: figures.dailySpending(budget, transactions: transactions, categories: categories),
            total: progress.total, now: now)
        errorMessage = nil
    }
}
