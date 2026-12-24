import Foundation
import Testing

@testable import GerFin

@MainActor
struct BudgetSeriesTests {
    private func series(_ budgets: [BudgetDTO], now: String) -> [BudgetSeries] {
        BudgetSeries.make(from: budgets, now: Fixtures.date(now))
    }

    @Test func latestRowWins() {
        let result = series(
            [
                Fixtures.budget("sep", start: "2026-09-01T00:00:00Z", end: "2026-09-30T00:00:00Z", seriesId: "s"),
                Fixtures.budget("oct", seriesId: "s"),
                Fixtures.budget("other"),
            ], now: "2026-10-09T00:00:00Z")
        #expect(result.count == 2)
        #expect(result.first { $0.id == "s" }?.latest.id == "oct")
    }

    @Test func currentWhenNowInPeriod() {
        #expect(series([Fixtures.budget()], now: "2026-10-31T23:00:00Z").first?.status == .current)
    }

    @Test func renewingWhenEndedAndRepeating() {
        #expect(series([Fixtures.budget()], now: "2026-11-01T00:00:00Z").first?.status == .renewing)
    }

    @Test func endedWhenEndedAndNotRepeating() {
        #expect(series([Fixtures.budget(isRepeating: false)], now: "2026-11-01T00:00:00Z").first?.status == .ended)
    }

    @Test func endedWhenInactive() {
        #expect(series([Fixtures.budget(isActive: false)], now: "2026-10-09T00:00:00Z").first?.status == .ended)
    }
}
