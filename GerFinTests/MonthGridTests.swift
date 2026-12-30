import Foundation
import Testing

@testable import GerFin

@MainActor
struct MonthGridTests {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }

    private let now = Fixtures.date("2026-10-20T10:30:00Z")

    @Test func yearsSpanOldestToCurrent() {
        let years = MonthGrid.years(oldest: Fixtures.date("2024-03-05T09:00:00Z"), now: now, calendar: calendar)
        #expect(years == 2024...2026)
    }

    @Test func yearsCollapseWhenOldestIsCurrentYear() {
        let years = MonthGrid.years(oldest: Fixtures.date("2026-02-05T09:00:00Z"), now: now, calendar: calendar)
        #expect(years == 2026...2026)
    }

    @Test func futureMonthsOfCurrentYearAreNotSelectable() {
        #expect(MonthGrid.isSelectable(year: 2026, month: 10, now: now, calendar: calendar))
        #expect(!MonthGrid.isSelectable(year: 2026, month: 11, now: now, calendar: calendar))
        #expect(!MonthGrid.isSelectable(year: 2027, month: 1, now: now, calendar: calendar))
    }

    @Test func pastYearsAreFullySelectable() {
        for month in 1...12 {
            #expect(MonthGrid.isSelectable(year: 2025, month: month, now: now, calendar: calendar))
        }
    }
}
