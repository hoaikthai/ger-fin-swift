import Foundation
import Testing

@testable import GerFin

@MainActor
struct ReportBucketsTests {
    private func makeCalendar() -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        calendar.firstWeekday = 2
        return calendar
    }

    private func day(_ value: String) -> Date { Fixtures.date("\(value)T00:00:00Z") }

    private func period(_ kind: ReportKind, containing value: String) -> ReportPeriod {
        ReportPeriod.containing(day(value), kind: kind, calendar: makeCalendar())
    }

    @Test func monthShortIsSixMonths() {
        let buckets = ReportBuckets.make(
            for: period(.month, containing: "2026-12-20"), size: .short, calendar: makeCalendar())
        #expect(buckets.unit == .month)
        #expect(buckets.ranges.count == 6)
        #expect(buckets.ranges.first == day("2026-07-01")..<day("2026-08-01"))
        #expect(buckets.ranges.last == day("2026-12-01")..<day("2027-01-01"))
        #expect(buckets.highlightsLast)
        #expect(buckets.previousYear == nil)
        #expect(buckets.earliestStart == day("2026-07-01"))
    }

    @Test func monthLongIsTwelve() {
        let buckets = ReportBuckets.make(
            for: period(.month, containing: "2026-12-20"), size: .long, calendar: makeCalendar())
        #expect(buckets.ranges.count == 12)
        #expect(buckets.ranges.first?.lowerBound == day("2026-01-01"))
    }

    @Test func weekShortIsEight() {
        let chosen = period(.week, containing: "2026-12-16")
        let buckets = ReportBuckets.make(for: chosen, size: .short, calendar: makeCalendar())
        #expect(buckets.unit == .week)
        #expect(buckets.ranges.count == 8)
        #expect(buckets.ranges.last == chosen.start..<chosen.end)
        #expect(buckets.ranges.first?.lowerBound == day("2026-10-26"))
        #expect(buckets.highlightsLast)
    }

    @Test func weekLongIsSixteen() {
        let buckets = ReportBuckets.make(
            for: period(.week, containing: "2026-12-16"), size: .long, calendar: makeCalendar())
        #expect(buckets.ranges.count == 16)
    }

    @Test func quarterLongIsEight() {
        let buckets = ReportBuckets.make(
            for: period(.quarter, containing: "2026-11-03"), size: .long, calendar: makeCalendar())
        #expect(buckets.unit == .quarter)
        #expect(buckets.ranges.count == 8)
        #expect(buckets.ranges.first == day("2025-01-01")..<day("2025-04-01"))
        #expect(buckets.ranges.last == day("2026-10-01")..<day("2027-01-01"))
        #expect(buckets.highlightsLast)
    }

    @Test func quarterShortIsFour() {
        let buckets = ReportBuckets.make(
            for: period(.quarter, containing: "2026-11-03"), size: .short, calendar: makeCalendar())
        #expect(buckets.ranges.count == 4)
        #expect(buckets.ranges.first?.lowerBound == day("2026-01-01"))
    }

    @Test func yearIsTwelveMonthsWithPreviousYear() {
        let buckets = ReportBuckets.make(
            for: period(.year, containing: "2026-06-15"), size: .long, calendar: makeCalendar())
        #expect(buckets.unit == .month)
        #expect(buckets.ranges.count == 12)
        #expect(buckets.ranges.first == day("2026-01-01")..<day("2026-02-01"))
        #expect(buckets.ranges.last == day("2026-12-01")..<day("2027-01-01"))
        #expect(buckets.previousYear?.count == 12)
        #expect(buckets.previousYear?.first == day("2025-01-01")..<day("2025-02-01"))
        #expect(buckets.previousYear?.last == day("2025-12-01")..<day("2026-01-01"))
        #expect(!buckets.highlightsLast)
        #expect(buckets.earliestStart == day("2025-01-01"))
    }

    @Test func customDaysUpTo31() {
        let calendar = makeCalendar()
        let custom = ReportPeriod.custom(from: day("2026-12-05"), to: day("2026-12-20"), calendar: calendar)
        let buckets = ReportBuckets.make(for: custom, size: .short, calendar: calendar)
        #expect(buckets.unit == .day)
        #expect(buckets.ranges.count == 16)
        #expect(buckets.ranges.first == day("2026-12-05")..<day("2026-12-06"))
        #expect(buckets.ranges.last == day("2026-12-20")..<day("2026-12-21"))
        #expect(!buckets.highlightsLast)
        #expect(buckets.previousYear == nil)
    }

    @Test func customWeeksClipped() {
        let calendar = makeCalendar()
        let custom = ReportPeriod.custom(from: day("2026-10-01"), to: day("2026-12-20"), calendar: calendar)
        let buckets = ReportBuckets.make(for: custom, size: .short, calendar: calendar)
        #expect(buckets.unit == .week)
        #expect(buckets.ranges.first == day("2026-10-01")..<day("2026-10-05"))
        #expect(buckets.ranges.last == day("2026-12-14")..<day("2026-12-21"))
        #expect(buckets.ranges.count == 12)
    }

    @Test func customMonthsOver26Weeks() {
        let calendar = makeCalendar()
        let custom = ReportPeriod.custom(from: day("2026-01-15"), to: day("2026-12-20"), calendar: calendar)
        let buckets = ReportBuckets.make(for: custom, size: .short, calendar: calendar)
        #expect(buckets.unit == .month)
        #expect(buckets.ranges.count == 12)
        #expect(buckets.ranges.first == day("2026-01-15")..<day("2026-02-01"))
        #expect(buckets.ranges.last == day("2026-12-01")..<day("2026-12-21"))
        #expect(!buckets.highlightsLast)
    }
}
