import Foundation
import Testing

@testable import GerFin

struct DateChoiceTests {
    static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }()

    static func date(_ day: Int, _ hour: Int, _ minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour, minute: minute))!
    }

    @Test func classifiesTodayYesterdayAndOther() {
        let now = Self.date(30, 9)
        #expect(DateChoice.of(Self.date(30, 0), now: now, calendar: Self.calendar) == .today)
        #expect(DateChoice.of(Self.date(29, 23, 59), now: now, calendar: Self.calendar) == .yesterday)
        #expect(DateChoice.of(Self.date(28, 12), now: now, calendar: Self.calendar) == .other)
    }

    @Test func classificationFollowsMidnight() {
        let before = Self.date(30, 23, 59)
        let after = Self.date(31, 0, 1)
        let value = Self.date(30, 12)
        #expect(DateChoice.of(value, now: before, calendar: Self.calendar) == .today)
        #expect(DateChoice.of(value, now: after, calendar: Self.calendar) == .yesterday)
    }

    @Test func yesterdayKeepsTheTimeOfDay() {
        let now = Self.date(30, 9)
        let result = DateChoice.date(
            for: .yesterday, keeping: Self.date(25, 18, 45), now: now, calendar: Self.calendar)
        #expect(result == Self.date(29, 18, 45))
    }

    @Test func todayNeverPassesNow() {
        let now = Self.date(30, 9)
        let result = DateChoice.date(for: .today, keeping: Self.date(25, 18, 45), now: now, calendar: Self.calendar)
        #expect(result == now)
    }

    @Test func todayKeepsAnEarlierTimeOfDay() {
        let now = Self.date(30, 20)
        let result = DateChoice.date(for: .today, keeping: Self.date(25, 8, 15), now: now, calendar: Self.calendar)
        #expect(result == Self.date(30, 8, 15))
    }
}
