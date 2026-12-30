import Foundation
import Testing

@testable import GerFin

@MainActor
struct ReportPeriodTests {
    let locale = Locale(identifier: "en_US")

    private func makeCalendar(firstWeekday: Int = 2) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        calendar.firstWeekday = firstWeekday
        return calendar
    }

    private func day(_ value: String) -> Date { Fixtures.date("\(value)T00:00:00Z") }

    @Test func monthContainingDate() {
        let calendar = makeCalendar()
        let period = ReportPeriod.containing(day("2026-12-20"), kind: .month, calendar: calendar)
        #expect(period.start == Fixtures.date("2026-12-01T00:00:00Z"))
        #expect(period.end == Fixtures.date("2027-01-01T00:00:00Z"))
        #expect(period.title(calendar: calendar, locale: locale) == "December 2026")
    }

    @Test func quarterContainingDate() {
        let calendar = makeCalendar()
        let period = ReportPeriod.containing(day("2026-11-03"), kind: .quarter, calendar: calendar)
        #expect(period.start == day("2026-10-01"))
        #expect(period.end == day("2027-01-01"))
        #expect(period.title(calendar: calendar, locale: locale) == "Q4 2026")
        #expect(period.previous(calendar: calendar).title(calendar: calendar, locale: locale) == "Q3 2026")
        #expect(period.comparisonName(calendar: calendar, locale: locale) == "Q3")
    }

    @Test func yearNames() {
        let calendar = makeCalendar()
        let period = ReportPeriod.containing(day("2026-06-15"), kind: .year, calendar: calendar)
        #expect(period.start == day("2026-01-01"))
        #expect(period.end == day("2027-01-01"))
        #expect(period.title(calendar: calendar, locale: locale) == "2026")
        #expect(period.comparisonName(calendar: calendar, locale: locale) == "2025")
    }

    @Test func monthComparisonName() {
        let calendar = makeCalendar()
        let period = ReportPeriod.containing(day("2026-12-20"), kind: .month, calendar: calendar)
        #expect(period.comparisonName(calendar: calendar, locale: locale) == "Nov")
    }

    @Test func weekStartsOnFirstWeekday() {
        let monday = ReportPeriod.containing(day("2026-12-23"), kind: .week, calendar: makeCalendar())
        #expect(monday.start == day("2026-12-21"))
        let sunday = ReportPeriod.containing(day("2026-12-23"), kind: .week, calendar: makeCalendar(firstWeekday: 1))
        #expect(sunday.start == day("2026-12-20"))
    }

    @Test func weekTitleAndComparisonName() {
        let calendar = makeCalendar()
        let period = ReportPeriod.containing(day("2026-12-23"), kind: .week, calendar: calendar)
        #expect(period.title(calendar: calendar, locale: locale) == "Dec 21 – 27")
        #expect(period.comparisonName(calendar: calendar, locale: locale) == "Dec 14 – 20")
    }

    @Test func weekAcrossYearEnd() {
        let calendar = makeCalendar()
        let period = ReportPeriod.containing(day("2026-12-31"), kind: .week, calendar: calendar)
        #expect(period.start == day("2026-12-28"))
        #expect(period.end == day("2027-01-04"))
        #expect(period.title(calendar: calendar, locale: locale) == "Dec 28 – Jan 3")
        #expect(period.next(calendar: calendar).start == day("2027-01-04"))
    }

    @Test func customSwapsAndIncludesTo() {
        let calendar = makeCalendar()
        let period = ReportPeriod.custom(from: day("2026-12-20"), to: day("2026-12-05"), calendar: calendar)
        #expect(period.kind == .custom)
        #expect(period.start == day("2026-12-05"))
        #expect(period.end == day("2026-12-21"))
        #expect(period.dayCount(calendar: calendar) == 16)
        #expect(period.title(calendar: calendar, locale: locale) == "Dec 5 – 20, 2026")
        let previous = period.previous(calendar: calendar)
        #expect(previous.start == day("2026-11-19"))
        #expect(previous.end == day("2026-12-05"))
        #expect(period.comparisonName(calendar: calendar, locale: locale) == "Nov 19 – Dec 4")
    }

    @Test func customNextMovesByDayCount() {
        let calendar = makeCalendar()
        let period = ReportPeriod.custom(from: day("2026-12-05"), to: day("2026-12-20"), calendar: calendar)
        let next = period.next(calendar: calendar)
        #expect(next.start == day("2026-12-21"))
        #expect(next.end == day("2027-01-06"))
    }

    @Test func customNextClipsAtToday() {
        let calendar = makeCalendar()
        let now = Fixtures.date("2026-12-31T10:00:00Z")
        let period = ReportPeriod.custom(from: day("2026-12-01"), to: day("2026-12-20"), calendar: calendar)
        #expect(period.hasNext(now: now, calendar: calendar))
        let next = period.next(now: now, calendar: calendar)
        #expect(next.start == day("2026-12-21"))
        #expect(next.end == day("2027-01-01"))
        #expect(next.dayCount(calendar: calendar) == 11)
    }

    @Test func customHasNoNextWhenEndingToday() {
        let calendar = makeCalendar()
        let now = Fixtures.date("2026-12-31T10:00:00Z")
        let period = ReportPeriod.custom(from: day("2026-12-20"), to: day("2026-12-31"), calendar: calendar)
        #expect(!period.hasNext(now: now, calendar: calendar))
    }

    @Test func customAcrossYearEnd() {
        let calendar = makeCalendar()
        let period = ReportPeriod.custom(from: day("2026-12-20"), to: day("2027-01-05"), calendar: calendar)
        #expect(period.title(calendar: calendar, locale: locale) == "Dec 20, 2026 – Jan 5, 2027")
        #expect(period.dayCount(calendar: calendar) == 17)
    }

    @Test func customComparesDaysJustBefore() {
        let calendar = makeCalendar()
        let period = ReportPeriod.custom(from: day("2026-12-05"), to: day("2026-12-20"), calendar: calendar)
        let now = Fixtures.date("2027-02-01T10:00:00Z")
        #expect(period.figureRange(now: now, calendar: calendar) == day("2026-12-05")..<day("2026-12-21"))
        #expect(period.comparisonRange(now: now, calendar: calendar) == day("2026-11-19")..<day("2026-12-05"))
    }

    @Test func currentUsesNow() {
        let calendar = makeCalendar()
        let period = ReportPeriod.current(.month, now: Fixtures.date("2026-12-20T15:00:00Z"), calendar: calendar)
        #expect(period.start == day("2026-12-01"))
    }

    @Test func runningMonthComparesSameDays() {
        let calendar = makeCalendar()
        let now = Fixtures.date("2026-12-20T15:00:00Z")
        let period = ReportPeriod.current(.month, now: now, calendar: calendar)
        #expect(period.figureRange(now: now, calendar: calendar) == day("2026-12-01")..<day("2026-12-21"))
        #expect(period.comparisonRange(now: now, calendar: calendar) == day("2026-11-01")..<day("2026-11-21"))
    }

    @Test func lastDayOfRunningMonthComparesSameDays() {
        let calendar = makeCalendar()
        let now = Fixtures.date("2026-11-30T15:00:00Z")
        let period = ReportPeriod.current(.month, now: now, calendar: calendar)
        #expect(period.comparisonRange(now: now, calendar: calendar) == day("2026-10-01")..<day("2026-10-31"))
    }

    @Test func lastDayOfRunningQuarterComparesSameDays() {
        let calendar = makeCalendar()
        let now = Fixtures.date("2026-12-31T10:00:00Z")
        let period = ReportPeriod.current(.quarter, now: now, calendar: calendar)
        #expect(period.comparisonRange(now: now, calendar: calendar) == day("2026-07-01")..<day("2026-10-01"))
    }

    @Test func runningMonthComparisonCapsAtShortMonth() {
        let calendar = makeCalendar()
        let now = Fixtures.date("2026-03-31T15:00:00Z")
        let period = ReportPeriod.current(.month, now: now, calendar: calendar)
        #expect(period.comparisonRange(now: now, calendar: calendar) == day("2026-02-01")..<day("2026-03-01"))
    }

    @Test func pastMonthComparesWholeMonth() {
        let calendar = makeCalendar()
        let now = Fixtures.date("2026-12-20T15:00:00Z")
        let period = ReportPeriod.containing(day("2026-11-10"), kind: .month, calendar: calendar)
        #expect(period.figureRange(now: now, calendar: calendar) == day("2026-11-01")..<day("2026-12-01"))
        #expect(period.comparisonRange(now: now, calendar: calendar) == day("2026-10-01")..<day("2026-11-01"))
    }

    @Test func futurePeriodHasEmptyFigureRange() {
        let calendar = makeCalendar()
        let now = Fixtures.date("2026-12-20T15:00:00Z")
        let period = ReportPeriod.containing(day("2027-02-10"), kind: .month, calendar: calendar)
        #expect(period.figureRange(now: now, calendar: calendar).isEmpty)
    }

    @Test func hasNextOnlyBeforeToday() {
        let calendar = makeCalendar()
        let now = Fixtures.date("2026-12-20T15:00:00Z")
        #expect(!ReportPeriod.current(.month, now: now, calendar: calendar).hasNext(now: now, calendar: calendar))
        let november = ReportPeriod.containing(day("2026-11-10"), kind: .month, calendar: calendar)
        #expect(november.hasNext(now: now, calendar: calendar))
    }
}
