import Foundation
import Observation

@MainActor
@Observable
final class EventDetailModel {
    private(set) var event: EventDTO?
    private(set) var figures: EventFigures?
    private(set) var currency = DashboardViewModel.fallbackCurrency
    private(set) var days: [DaySection] = []
    private(set) var errorMessage: String?

    let eventId: String
    @ObservationIgnored private let reader: LocalReader
    @ObservationIgnored private let calendar: Calendar

    init(eventId: String, reader: LocalReader, calendar: Calendar = .current) {
        self.eventId = eventId
        self.reader = reader
        self.calendar = calendar
    }

    var revision: Int { reader.revision }

    func load() {
        do {
            event = try reader.events().first { $0.id == eventId }
            let baseCurrency = try reader.settings()?.baseCurrency ?? DashboardViewModel.fallbackCurrency
            currency = baseCurrency
            let accounts = try reader.all(AccountDTO.self)
            let transactions = try reader.transactions(eventId: eventId)
            figures = EventFigures(
                transactions: transactions, accounts: accounts, baseCurrency: baseCurrency,
                rates: try reader.rates())
            let categoryNames = Dictionary(
                try reader.all(CategoryDTO.self).map { ($0.id, $0.name) },
                uniquingKeysWith: { first, _ in first })
            let currencies = Dictionary(accounts.map { ($0.id, $0.currency) }, uniquingKeysWith: { first, _ in first })
            let statuses = try reader.rowStatuses()
            let items = transactions.map { tx in
                TransactionItem(
                    tx, categoryNames: categoryNames, currencies: currencies,
                    fallbackCurrency: baseCurrency, status: statuses[tx.id])
            }
            days = DaySection.group(items, calendar: calendar)
            errorMessage = nil
        } catch {
            errorMessage = String(localized: "errors.unexpected")
        }
    }

    func dismissError() {
        errorMessage = nil
    }
}
