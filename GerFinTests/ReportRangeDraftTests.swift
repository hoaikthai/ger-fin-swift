import Foundation
import Testing

@testable import GerFin

@MainActor
struct ReportRangeDraftTests {
    private func makeCalendar() -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        calendar.firstWeekday = 2
        return calendar
    }

    private func day(_ value: String) -> Date { Fixtures.date("\(value)T00:00:00Z") }

    @Test func firstTapSetsFrom() {
        var draft = ReportRangeDraft()
        draft.tap(day("2026-12-05"), calendar: makeCalendar())
        #expect(draft.from == day("2026-12-05"))
        #expect(draft.to == nil)
    }

    @Test func secondTapBeforeFromSwaps() {
        let calendar = makeCalendar()
        var draft = ReportRangeDraft()
        draft.tap(day("2026-12-10"), calendar: calendar)
        draft.tap(day("2026-12-03"), calendar: calendar)
        #expect(draft.from == day("2026-12-03"))
        #expect(draft.to == day("2026-12-10"))
        #expect(draft.dayCount(calendar: calendar) == 8)
    }

    @Test func thirdTapRestarts() {
        let calendar = makeCalendar()
        var draft = ReportRangeDraft()
        draft.tap(day("2026-12-03"), calendar: calendar)
        draft.tap(day("2026-12-10"), calendar: calendar)
        draft.tap(day("2026-12-20"), calendar: calendar)
        #expect(draft.from == day("2026-12-20"))
        #expect(draft.to == nil)
    }

    @Test func periodNeedsBothDays() {
        let calendar = makeCalendar()
        var draft = ReportRangeDraft()
        #expect(draft.period(calendar: calendar) == nil)
        draft.tap(day("2026-12-03"), calendar: calendar)
        #expect(draft.period(calendar: calendar) == nil)
        #expect(draft.dayCount(calendar: calendar) == nil)
        draft.tap(day("2026-12-05"), calendar: calendar)
        #expect(
            draft.period(calendar: calendar)
                == ReportPeriod.custom(from: day("2026-12-03"), to: day("2026-12-05"), calendar: calendar))
    }

    @Test func oneDayRangeIsAllowed() {
        let calendar = makeCalendar()
        var draft = ReportRangeDraft()
        draft.tap(day("2026-12-03"), calendar: calendar)
        draft.tap(day("2026-12-03"), calendar: calendar)
        #expect(draft.from == day("2026-12-03"))
        #expect(draft.to == day("2026-12-03"))
        #expect(draft.dayCount(calendar: calendar) == 1)
    }
}
