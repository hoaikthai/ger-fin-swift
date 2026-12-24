import Foundation
import Testing

@testable import GerFin

struct RecurrenceScheduleTests {
    private func at(_ iso: String) -> Date { JSONCoding.parseDate(iso)! }

    private func utcDay(_ y: Int, _ m: Int, _ d: Int, hour: Int = 12) -> Date {
        BudgetPeriod.utc.date(from: DateComponents(year: y, month: m, day: d, hour: hour))!
    }

    private func steps(from start: Date, _ frequency: RecurrenceFrequency, count: Int) -> [Date] {
        let anchor = BudgetPeriod.utc.component(.day, from: start)
        var result = [start]
        for _ in 0..<count { result.append(RecurrenceSchedule.next(after: result.last!, frequency: frequency, anchorDay: anchor)) }
        return result
    }

    @Test func monthlyAnchorsOnStartDay() {
        #expect(
            steps(from: utcDay(2026, 1, 31), .monthly, count: 3)
                == [utcDay(2026, 1, 31), utcDay(2026, 2, 28), utcDay(2026, 3, 31), utcDay(2026, 4, 30)])
        #expect(steps(from: utcDay(2028, 1, 31), .monthly, count: 1) == [utcDay(2028, 1, 31), utcDay(2028, 2, 29)])
    }

    @Test func yearlyLeapDay() {
        #expect(
            steps(from: utcDay(2024, 2, 29), .yearly, count: 2)
                == [utcDay(2024, 2, 29), utcDay(2025, 2, 28), utcDay(2026, 2, 28)])
    }

    @Test func dailyWeekly() {
        #expect(
            steps(from: utcDay(2026, 12, 30), .daily, count: 2)
                == [utcDay(2026, 12, 30), utcDay(2026, 12, 31), utcDay(2027, 1, 1)])
        #expect(steps(from: utcDay(2026, 12, 30), .weekly, count: 1) == [utcDay(2026, 12, 30), utcDay(2027, 1, 6)])
    }

    @Test func nextKeepsTimeOfDay() {
        let start = utcDay(2026, 1, 31, hour: 7)
        #expect(RecurrenceSchedule.next(after: start, frequency: .monthly, anchorDay: 31) == utcDay(2026, 2, 28, hour: 7))
    }

    @Test func wireDayUsesLocalCalendarDay() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Ho_Chi_Minh")!
        #expect(RecurrenceSchedule.wireDay(at("2026-12-23T18:00:00Z"), calendar: calendar) == at("2026-12-24T12:00:00Z"))
    }

    @Test func firstDueSkipsBackfill() {
        #expect(
            RecurrenceSchedule.firstDue(start: utcDay(2026, 10, 1), today: utcDay(2026, 12, 23, hour: 3), frequency: .monthly)
                == utcDay(2027, 1, 1))
        #expect(
            RecurrenceSchedule.firstDue(start: utcDay(2026, 11, 23), today: utcDay(2026, 12, 23, hour: 3), frequency: .monthly)
                == utcDay(2026, 12, 23))
        #expect(
            RecurrenceSchedule.firstDue(start: utcDay(2026, 12, 23), today: utcDay(2026, 12, 23, hour: 3), frequency: .monthly)
                == utcDay(2027, 1, 23))
    }

    @Test func firstOccurrenceMatchesServer() {
        #expect(
            RecurrenceSchedule.firstOccurrence(onOrAfter: utcDay(2026, 3, 15, hour: 0), start: utcDay(2026, 1, 31), frequency: .monthly)
                == utcDay(2026, 3, 31))
        #expect(
            RecurrenceSchedule.firstOccurrence(onOrAfter: utcDay(2026, 3, 31, hour: 0), start: utcDay(2026, 1, 31), frequency: .monthly)
                == utcDay(2026, 3, 31))
        #expect(
            RecurrenceSchedule.firstOccurrence(onOrAfter: utcDay(2026, 3, 9, hour: 0), start: utcDay(2026, 3, 1), frequency: .weekly)
                == utcDay(2026, 3, 15))
        #expect(
            RecurrenceSchedule.firstOccurrence(onOrAfter: utcDay(2026, 2, 1, hour: 0), start: utcDay(2026, 3, 1), frequency: .weekly)
                == utcDay(2026, 3, 1))
    }

    @Test func occurrencesRespectBoundsAndEndDate() {
        var template = RecurringTransactionDTO(
            id: "r", type: .expense, amount: 10, description: "x", categoryId: "c",
            accountId: "a", frequency: "weekly", startDate: utcDay(2026, 12, 1),
            nextDueDate: utcDay(2026, 12, 1))
        let all = RecurrenceSchedule.occurrences(of: template, from: utcDay(2026, 12, 8, hour: 0), before: utcDay(2026, 12, 30))
        #expect(all == [utcDay(2026, 12, 8), utcDay(2026, 12, 15), utcDay(2026, 12, 22), utcDay(2026, 12, 29)])

        template.endDate = utcDay(2026, 12, 22, hour: 0)
        let ended = RecurrenceSchedule.occurrences(of: template, from: utcDay(2026, 12, 8, hour: 0), before: utcDay(2026, 12, 30))
        #expect(ended == [utcDay(2026, 12, 8), utcDay(2026, 12, 15), utcDay(2026, 12, 22)])

        template.nextDueDate = nil
        #expect(RecurrenceSchedule.occurrences(of: template, from: utcDay(2026, 12, 1), before: utcDay(2027, 1, 1)).isEmpty)
        template.nextDueDate = utcDay(2026, 12, 1)
        template.frequency = "bogus"
        #expect(RecurrenceSchedule.occurrences(of: template, from: utcDay(2026, 12, 1), before: utcDay(2027, 1, 1)).isEmpty)
    }
}
