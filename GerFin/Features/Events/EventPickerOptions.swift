import Foundation

enum EventPickerOptions {
    static func make(events: [EventDTO], date: Date, calendar: Calendar = .current) -> [EventDTO] {
        let day = calendar.startOfDay(for: date)
        let active = events.filter { !$0.isArchived }
        func contains(_ event: EventDTO) -> Bool {
            guard let start = event.startDate, let end = event.endDate else { return false }
            return EventDays.local(start, calendar: calendar) <= day && day <= EventDays.local(end, calendar: calendar)
        }
        let byName: (EventDTO, EventDTO) -> Bool = {
            $0.name.localizedStandardCompare($1.name) == .orderedAscending
        }
        return active.filter(contains).sorted(by: byName) + active.filter { !contains($0) }.sorted(by: byName)
    }

    static func make(events: [EventDTO], date: Date, selectedId: String?, calendar: Calendar = .current)
        -> [EventDTO]
    {
        let options = make(events: events, date: date, calendar: calendar)
        guard let selectedId, !options.contains(where: { $0.id == selectedId }),
            let selected = events.first(where: { $0.id == selectedId })
        else { return options }
        return options + [selected]
    }
}

enum EventDays {
    static func local(_ wire: Date, calendar: Calendar) -> Date {
        let parts = BudgetPeriod.utc.dateComponents([.year, .month, .day], from: wire)
        return calendar.date(from: parts).map(calendar.startOfDay(for:)) ?? wire
    }
}
