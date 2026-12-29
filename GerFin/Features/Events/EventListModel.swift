import Foundation
import Observation

@MainActor
@Observable
final class EventListModel {
    private(set) var active: [EventRowItem] = []
    private(set) var archived: [EventRowItem] = []
    private(set) var errorMessage: String?

    @ObservationIgnored private let reader: LocalReader
    @ObservationIgnored private let calendar: Calendar

    init(reader: LocalReader, calendar: Calendar = .current) {
        self.reader = reader
        self.calendar = calendar
    }

    var revision: Int { reader.revision }
    var isEmpty: Bool { active.isEmpty && archived.isEmpty }

    func load() {
        do {
            let events = try reader.events()
            let baseCurrency = try reader.settings()?.baseCurrency ?? DashboardViewModel.fallbackCurrency
            let accounts = try reader.all(AccountDTO.self)
            let rates = try reader.rates()
            let grouped = Dictionary(grouping: try reader.all(TransactionDTO.self).filter { $0.eventId != nil }) {
                $0.eventId ?? ""
            }
            func row(_ event: EventDTO) -> EventRowItem {
                let figures = EventFigures(
                    transactions: grouped[event.id] ?? [], accounts: accounts,
                    baseCurrency: baseCurrency, rates: rates)
                return EventRowItem(
                    id: event.id, name: event.name, icon: EmojiIcon.event(event), dateRange: range(of: event),
                    transactionCount: figures.transactionCount, spent: figures.spent, currency: baseCurrency)
            }
            active = ordered(events.filter { !$0.isArchived }).map(row)
            archived = ordered(events.filter(\.isArchived)).map(row)
            errorMessage = nil
        } catch {
            errorMessage = String(localized: "errors.unexpected")
        }
    }

    func dismissError() {
        errorMessage = nil
    }

    private func range(of event: EventDTO) -> ClosedRange<Date>? {
        guard let start = event.startDate, let end = event.endDate else { return nil }
        let first = EventDays.local(start, calendar: calendar)
        let last = EventDays.local(end, calendar: calendar)
        return first <= last ? first...last : nil
    }

    private func ordered(_ events: [EventDTO]) -> [EventDTO] {
        let byName: (EventDTO, EventDTO) -> Bool = {
            $0.name.localizedStandardCompare($1.name) == .orderedAscending
        }
        let dated = events.filter { $0.startDate != nil }.sorted { lhs, rhs in
            guard let left = lhs.startDate, let right = rhs.startDate else { return false }
            return left != right ? left > right : byName(lhs, rhs)
        }
        return dated + events.filter { $0.startDate == nil }.sorted(by: byName)
    }
}
