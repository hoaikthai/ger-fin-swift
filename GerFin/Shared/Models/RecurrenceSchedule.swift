import Foundation

enum RecurrenceSchedule {
    private static let maxOccurrences = 1000

    private static let utc: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .gmt
        return calendar
    }()

    static func wireDay(_ date: Date, calendar: Calendar) -> Date {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return utc.date(from: DateComponents(year: parts.year, month: parts.month, day: parts.day, hour: 12)) ?? date
    }

    static func next(after date: Date, frequency: RecurrenceFrequency, anchorDay: Int) -> Date {
        switch frequency {
        case .daily: utc.date(byAdding: .day, value: 1, to: date) ?? date
        case .weekly: utc.date(byAdding: .day, value: 7, to: date) ?? date
        case .monthly: addingMonthsClamped(date, months: 1, anchorDay: anchorDay)
        case .yearly: addingMonthsClamped(date, months: 12, anchorDay: anchorDay)
        }
    }

    static func firstOccurrence(onOrAfter day: Date, start: Date, frequency: RecurrenceFrequency) -> Date {
        let anchorDay = utc.component(.day, from: start)
        var occurrence = start
        while utcDay(occurrence) < utcDay(day) {
            occurrence = next(after: occurrence, frequency: frequency, anchorDay: anchorDay)
        }
        return occurrence
    }

    static func firstDue(start: Date, today: Date, frequency: RecurrenceFrequency) -> Date {
        let anchorDay = utc.component(.day, from: start)
        let following = next(after: start, frequency: frequency, anchorDay: anchorDay)
        var occurrence = following
        while utcDay(occurrence) < utcDay(today) {
            occurrence = next(after: occurrence, frequency: frequency, anchorDay: anchorDay)
        }
        return occurrence
    }

    static func occurrences(of template: RecurringTransactionDTO, from lower: Date, before upper: Date) -> [Date] {
        guard let first = template.nextDueDate, let frequency = RecurrenceFrequency(rawValue: template.frequency) else {
            return []
        }
        let anchorDay = utc.component(.day, from: template.startDate)
        var result: [Date] = []
        var due = first
        var steps = 0
        while due < upper, steps < maxOccurrences {
            if let endDate = template.endDate, utcDay(due) > utcDay(endDate) { break }
            if utcDay(due) >= utcDay(lower) { result.append(due) }
            due = next(after: due, frequency: frequency, anchorDay: anchorDay)
            steps += 1
        }
        return result
    }

    private static func utcDay(_ date: Date) -> Date {
        utc.startOfDay(for: date)
    }

    private static func addingMonthsClamped(_ date: Date, months: Int, anchorDay: Int) -> Date {
        let parts = utc.dateComponents([.year, .month, .hour, .minute, .second, .nanosecond], from: date)
        var firstOfMonth = DateComponents(year: parts.year, month: parts.month, day: 1, hour: parts.hour,
                                          minute: parts.minute, second: parts.second, nanosecond: parts.nanosecond)
        guard let first = utc.date(from: firstOfMonth),
              let target = utc.date(byAdding: .month, value: months, to: first),
              let lastDay = utc.range(of: .day, in: .month, for: target)?.count else { return date }
        firstOfMonth = utc.dateComponents([.year, .month, .hour, .minute, .second, .nanosecond], from: target)
        firstOfMonth.day = min(anchorDay, lastDay)
        return utc.date(from: firstOfMonth) ?? date
    }
}
