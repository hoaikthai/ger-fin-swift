import Foundation

struct BudgetForecast: Equatable {
    struct Point: Equatable {
        let day: Date
        let amount: Decimal
    }

    let actual: [Point]
    let projection: [Point]
    let ideal: [Point]
    let averagePerDay: Decimal?
    let projectedSpent: Decimal?
    let projectedLeft: Decimal?

    static func make(budget: BudgetDTO, daily: [Date: Decimal], total: Decimal, now: Date) -> BudgetForecast {
        let calendar = BudgetPeriod.utc
        let start = budget.periodStart
        let end = budget.periodEnd
        let today = BudgetPeriod.utcToday(now)
        let ideal = [Point(day: start, amount: 0), Point(day: end, amount: total)]
        guard start <= today else {
            return BudgetForecast(
                actual: [], projection: [], ideal: ideal, averagePerDay: nil, projectedSpent: nil,
                projectedLeft: nil)
        }
        let lastDay = min(today, end)
        var actual: [Point] = []
        var cumulative: Decimal = 0
        var day = start
        let later = daily.filter { $0.key > lastDay && $0.key <= end }.values.reduce(0, +)
        while day <= lastDay {
            cumulative += daily[day] ?? 0
            if day == lastDay { cumulative += later }
            actual.append(Point(day: day, amount: cumulative))
            guard let next = calendar.date(byAdding: .day, value: 1, to: day) else { break }
            day = next
        }
        guard today <= end else {
            return BudgetForecast(
                actual: actual, projection: [], ideal: ideal, averagePerDay: nil, projectedSpent: nil,
                projectedLeft: nil)
        }
        let elapsed = (calendar.dateComponents([.day], from: start, to: today).day ?? 0) + 1
        let remaining = calendar.dateComponents([.day], from: today, to: end).day ?? 0
        let average = cumulative / Decimal(elapsed)
        let projected = cumulative + average * Decimal(remaining)
        return BudgetForecast(
            actual: actual,
            projection: [Point(day: today, amount: cumulative), Point(day: end, amount: projected)],
            ideal: ideal, averagePerDay: average, projectedSpent: projected, projectedLeft: total - projected)
    }
}
