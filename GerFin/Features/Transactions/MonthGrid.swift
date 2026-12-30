import Foundation

struct MonthGrid {
    static func years(oldest: Date, now: Date, calendar: Calendar) -> ClosedRange<Int> {
        let last = calendar.component(.year, from: now)
        let first = min(calendar.component(.year, from: oldest), last)
        return first...last
    }

    static func isSelectable(year: Int, month: Int, now: Date, calendar: Calendar) -> Bool {
        let currentYear = calendar.component(.year, from: now)
        if year != currentYear { return year < currentYear }
        return month <= calendar.component(.month, from: now)
    }
}
