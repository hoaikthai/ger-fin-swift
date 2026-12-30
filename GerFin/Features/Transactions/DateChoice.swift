import Foundation

enum DateChoice: Equatable {
    case today
    case yesterday
    case other

    static func of(_ date: Date, now: Date, calendar: Calendar) -> DateChoice {
        if calendar.isDate(date, inSameDayAs: now) { return .today }
        guard let yesterday = calendar.date(byAdding: .day, value: -1, to: now),
            calendar.isDate(date, inSameDayAs: yesterday)
        else { return .other }
        return .yesterday
    }

    static func date(for choice: DateChoice, keeping time: Date, now: Date, calendar: Calendar) -> Date {
        let offset =
            switch choice {
            case .today, .other: 0
            case .yesterday: -1
            }
        guard let day = calendar.date(byAdding: .day, value: offset, to: now) else { return time }
        let clock = calendar.dateComponents([.hour, .minute, .second], from: time)
        let moved = calendar.date(bySettingHour: clock.hour ?? 0, minute: clock.minute ?? 0, second: clock.second ?? 0, of: day)
        return min(moved ?? day, now)
    }
}
