import Foundation

enum AppCalendar {
    static func make(firstWeekday: Int, phone: Calendar = .autoupdatingCurrent) -> Calendar {
        guard (1...7).contains(firstWeekday) else { return phone }
        var calendar = phone
        calendar.firstWeekday = firstWeekday
        return calendar
    }
}
