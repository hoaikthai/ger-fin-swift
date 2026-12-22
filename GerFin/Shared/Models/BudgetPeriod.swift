import Foundation

enum BudgetPeriod {
    static let utc: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .gmt
        return calendar
    }()

    static func utcToday(_ now: Date) -> Date {
        utc.startOfDay(for: now)
    }

    static func bounds(_ type: BudgetPeriodType, now: Date, customEnd: Date? = nil) -> (start: Date, end: Date) {
        let today = utcToday(now)
        let parts = utc.dateComponents([.year, .month], from: today)
        let year = parts.year ?? 1970
        let month = parts.month ?? 1
        switch type {
        case .monthly:
            let start = utcDate(year: year, month: month, day: 1)
            let nextStart = utc.date(byAdding: .month, value: 1, to: start) ?? start
            return (start, utc.date(byAdding: .day, value: -1, to: nextStart) ?? start)
        case .yearly:
            return (utcDate(year: year, month: 1, day: 1), utcDate(year: year, month: 12, day: 31))
        case .custom:
            return (today, customEnd ?? today)
        }
    }

    static func utcDate(year: Int, month: Int, day: Int) -> Date {
        utc.date(from: DateComponents(year: year, month: month, day: day)) ?? Date(timeIntervalSince1970: 0)
    }

    static func wireDate(_ date: Date) -> String {
        let parts = utc.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }
}
