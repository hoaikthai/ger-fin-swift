import Foundation
import Testing

@testable import GerFin

struct AppCalendarTests {
    private func phone(_ firstWeekday: Int) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.firstWeekday = firstWeekday
        return calendar
    }

    @Test func zeroKeepsPhone() {
        #expect(AppCalendar.make(firstWeekday: 0, phone: phone(2)).firstWeekday == 2)
    }

    @Test func dayOverridesPhone() {
        #expect(AppCalendar.make(firstWeekday: 2, phone: phone(1)).firstWeekday == 2)
    }

    @Test func outOfRangeKeepsPhone() {
        #expect(AppCalendar.make(firstWeekday: 8, phone: phone(3)).firstWeekday == 3)
    }
}
