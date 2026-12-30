import Foundation

struct ReportRangeDraft: Equatable {
    var from: Date?
    var to: Date?

    mutating func tap(_ day: Date, calendar: Calendar) {
        let day = calendar.startOfDay(for: day)
        guard let first = from, to == nil else {
            from = day
            to = nil
            return
        }
        from = min(first, day)
        to = max(first, day)
    }

    func period(calendar: Calendar) -> ReportPeriod? {
        guard let from, let to else { return nil }
        return .custom(from: from, to: to, calendar: calendar)
    }

    func dayCount(calendar: Calendar) -> Int? {
        period(calendar: calendar)?.dayCount(calendar: calendar)
    }
}
