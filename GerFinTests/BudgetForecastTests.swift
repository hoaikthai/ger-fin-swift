import Foundation
import Testing

@testable import GerFin

@MainActor
struct BudgetForecastTests {
    private let budget = Fixtures.budget(
        "b", amount: 3_000_000, start: "2026-11-01T00:00:00Z", end: "2026-11-30T00:00:00Z")

    private func daily(through day: Int, amount: Decimal = 100_000) -> [Date: Decimal] {
        var result: [Date: Decimal] = [:]
        for index in 0..<day {
            let date = BudgetPeriod.utc.date(byAdding: .day, value: index, to: budget.periodStart) ?? budget.periodStart
            result[date] = amount
        }
        return result
    }

    @Test func midPeriodProjectsAtAveragePace() {
        let forecast = BudgetForecast.make(
            budget: budget, daily: daily(through: 10), total: 3_000_000, now: Fixtures.date("2026-11-10T15:00:00Z"))
        #expect(forecast.actual.count == 10)
        #expect(forecast.actual.last?.amount == 1_000_000)
        #expect(forecast.averagePerDay == 100_000)
        #expect(forecast.projectedSpent == 3_000_000)
        #expect(forecast.projectedLeft == 0)
        #expect(forecast.projection.count == 2)
        #expect(forecast.projection.last?.amount == 3_000_000)
        #expect(forecast.ideal.map(\.amount) == [0, 3_000_000])
    }

    @Test func firstDayWithoutSpendingProjectsZero() {
        let forecast = BudgetForecast.make(
            budget: budget, daily: [:], total: 3_000_000, now: Fixtures.date("2026-11-01T08:00:00Z"))
        #expect(forecast.actual.count == 1)
        #expect(forecast.averagePerDay == 0)
        #expect(forecast.projectedSpent == 0)
        #expect(forecast.projectedLeft == 3_000_000)
    }

    @Test func futurePeriodHasNothing() {
        let forecast = BudgetForecast.make(
            budget: budget, daily: [:], total: 3_000_000, now: Fixtures.date("2026-10-20T08:00:00Z"))
        #expect(forecast.actual.isEmpty)
        #expect(forecast.projection.isEmpty)
        #expect(forecast.averagePerDay == nil)
        #expect(forecast.projectedSpent == nil)
        #expect(forecast.projectedLeft == nil)
    }

    @Test func endedPeriodKeepsActual() {
        let forecast = BudgetForecast.make(
            budget: budget, daily: daily(through: 30), total: 3_000_000, now: Fixtures.date("2026-12-05T08:00:00Z"))
        #expect(forecast.actual.count == 30)
        #expect(forecast.actual.last?.amount == 3_000_000)
        #expect(forecast.projection.isEmpty)
        #expect(forecast.averagePerDay == nil)
        #expect(forecast.projectedLeft == nil)
    }

    @Test func futureDatedSpendingCountsTowardToday() {
        var spending = daily(through: 10)
        spending[Fixtures.date("2026-11-20T00:00:00Z")] = 2_000_000
        let forecast = BudgetForecast.make(
            budget: budget, daily: spending, total: 3_000_000, now: Fixtures.date("2026-11-10T15:00:00Z"))
        #expect(forecast.actual.count == 10)
        #expect(forecast.actual.last?.amount == 3_000_000)
        #expect(forecast.projection.first?.amount == 3_000_000)
        #expect((forecast.projectedSpent ?? 0) >= 3_000_000)
        #expect(forecast.averagePerDay == 300_000)
        #expect(forecast.projectedSpent == 9_000_000)
    }
}
