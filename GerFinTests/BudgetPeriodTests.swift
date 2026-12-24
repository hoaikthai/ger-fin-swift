import Foundation
import Testing

@testable import GerFin

@MainActor
struct BudgetPeriodTests {
    private func instant(_ iso: String) -> Date {
        Fixtures.date(iso)
    }

    private func utc(_ year: Int, _ month: Int, _ day: Int) -> Date {
        BudgetPeriod.utcDate(year: year, month: month, day: day)
    }

    @Test func monthlyBounds() {
        let bounds = BudgetPeriod.bounds(.monthly, now: instant("2026-12-22T10:00:00Z"))

        #expect(bounds.start == utc(2026, 12, 1))
        #expect(bounds.end == utc(2026, 12, 31))
    }

    @Test func monthlyBoundsUseUTC() {
        let bounds = BudgetPeriod.bounds(.monthly, now: instant("2026-12-31T20:00:00-05:00"))

        #expect(bounds.start == utc(2027, 1, 1))
        #expect(bounds.end == utc(2027, 1, 31))
    }

    @Test func yearlyBounds() {
        let bounds = BudgetPeriod.bounds(.yearly, now: instant("2026-06-15T10:00:00Z"))

        #expect(bounds.start == utc(2026, 1, 1))
        #expect(bounds.end == utc(2026, 12, 31))
    }

    @Test func februaryLeapYear() {
        let bounds = BudgetPeriod.bounds(.monthly, now: instant("2028-02-10T10:00:00Z"))

        #expect(bounds.end == utc(2028, 2, 29))
    }

    @Test func customBounds() {
        let end = utc(2027, 1, 10)
        let bounds = BudgetPeriod.bounds(.custom, now: instant("2026-12-22T10:00:00Z"), customEnd: end)

        #expect(bounds.start == utc(2026, 12, 22))
        #expect(bounds.end == end)
    }

    @Test func wireDate() {
        #expect(BudgetPeriod.wireDate(utc(2027, 3, 15)) == "2027-03-15")
    }
}
