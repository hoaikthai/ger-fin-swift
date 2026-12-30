import Charts
import SwiftUI

struct BudgetForecastChart: View {
    let budget: BudgetDTO
    let forecast: BudgetForecast
    let total: Decimal
    let currency: String
    let isApproximate: Bool

    private var isOver: Bool { (forecast.projectedLeft ?? 0) < 0 }
    private var projectionColor: Color { isOver ? AppColors.expense : AppColors.primary }
    private var today: Date? { forecast.projection.first?.day }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            chart
                .frame(height: 220)
            legend
        }
        .accessibilityIdentifier("budgets.detail.chart")
    }

    private var chart: some View {
        Chart {
            RuleMark(y: .value("budgets.detail.budget", total.doubleValue))
                .foregroundStyle(AppColors.budget)
                .lineStyle(Self.budgetStroke)
            ForEach(Array(forecast.ideal.enumerated()), id: \.offset) { _, point in
                LineMark(
                    x: .value("budgets.detail.axisDay", point.day), y: .value("budgets.detail.axisAmount", point.amount.doubleValue),
                    series: .value("series", "ideal")
                )
                .foregroundStyle(.secondary)
                .lineStyle(Self.idealStroke)
            }
            ForEach(Array(forecast.actual.enumerated()), id: \.offset) { _, point in
                LineMark(
                    x: .value("budgets.detail.axisDay", point.day), y: .value("budgets.detail.axisAmount", point.amount.doubleValue),
                    series: .value("series", "actual")
                )
                .foregroundStyle(AppColors.primary)
                .lineStyle(Self.actualStroke)
            }
            ForEach(Array(forecast.projection.enumerated()), id: \.offset) { _, point in
                LineMark(
                    x: .value("budgets.detail.axisDay", point.day), y: .value("budgets.detail.axisAmount", point.amount.doubleValue),
                    series: .value("series", "projection")
                )
                .foregroundStyle(projectionColor)
                .lineStyle(Self.projectionStroke)
            }
            if let end = forecast.projection.last, forecast.projection.count > 1 {
                PointMark(x: .value("budgets.detail.axisDay", end.day), y: .value("budgets.detail.axisAmount", end.amount.doubleValue))
                    .foregroundStyle(projectionColor)
                    .symbolSize(30)
                    .annotation(position: .top, alignment: .trailing) {
                        Text(compact(end.amount))
                            .font(.caption2.bold())
                            .foregroundStyle(projectionColor)
                    }
            }
            if let today {
                RuleMark(x: .value("budgets.detail.axisDay", today))
                    .foregroundStyle(.secondary)
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 3]))
                    .annotation(position: .top, alignment: .center) {
                        Text("budgets.detail.today")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
            }
        }
        .chartXScale(domain: budget.periodStart...budget.periodEnd)
        .chartYScale(domain: 0...yMaximum)
        .chartXAxis {
            AxisMarks(values: xTicks) { value in
                AxisGridLine()
                AxisValueLabel {
                    if let date = value.as(Date.self) {
                        Text(date.formatted(Self.dayFormat))
                    }
                }
            }
        }
        .chartYAxis {
            AxisMarks(position: .leading, values: .automatic(desiredCount: 4)) { value in
                AxisGridLine()
                AxisValueLabel {
                    if let amount = value.as(Double.self) {
                        Text(Formatters.compactNumber(Decimal(amount)))
                    }
                }
            }
        }
    }

    private var legend: some View {
        HStack(spacing: 14) {
            legendItem("budgets.detail.actual", AppColors.primary, Self.actualStroke)
            legendItem("budgets.detail.projection", projectionColor, Self.projectionStroke)
            legendItem("budgets.detail.ideal", .secondary, Self.idealStroke)
            legendItem("budgets.detail.budget", AppColors.budget, Self.budgetStroke)
        }
        .font(.caption2)
        .foregroundStyle(.secondary)
    }

    private func legendItem(_ title: LocalizedStringKey, _ color: some ShapeStyle, _ stroke: StrokeStyle) -> some View {
        HStack(spacing: 4) {
            Path { path in
                path.move(to: CGPoint(x: 0, y: 4))
                path.addLine(to: CGPoint(x: 16, y: 4))
            }
            .stroke(color, style: stroke)
            .frame(width: 16, height: 8)
            Text(title)
                .lineLimit(1)
        }
    }

    private var yMaximum: Double {
        let highest = ([total] + forecast.actual.map(\.amount) + forecast.projection.map(\.amount)).max() ?? total
        return max(highest.doubleValue * 1.1, 1)
    }

    private var xTicks: [Date] {
        let calendar = BudgetPeriod.utc
        let length = calendar.dateComponents([.day], from: budget.periodStart, to: budget.periodEnd).day ?? 0
        let step = length <= 35 ? 7 : max(7, Int((Double(length) / 4).rounded(.up)))
        var ticks: [Date] = []
        var day = budget.periodStart
        while day < budget.periodEnd {
            ticks.append(day)
            guard let next = calendar.date(byAdding: .day, value: step, to: day) else { break }
            day = next
        }
        if ticks.count > 1, let last = ticks.last,
            let gap = calendar.dateComponents([.day], from: last, to: budget.periodEnd).day, gap < step / 2
        {
            ticks.removeLast()
        }
        ticks.append(budget.periodEnd)
        return ticks
    }

    private func compact(_ amount: Decimal) -> String {
        (isApproximate ? "≈ " : "") + Formatters.compactCurrency(amount, code: currency)
    }

    private static let actualStroke = StrokeStyle(lineWidth: 2.5)
    private static let projectionStroke = StrokeStyle(lineWidth: 2, dash: [6, 4])
    private static let idealStroke = StrokeStyle(lineWidth: 1, dash: [2, 3])
    private static let budgetStroke = StrokeStyle(lineWidth: 1)

    private static let dayFormat = Date.FormatStyle(timeZone: BudgetPeriod.utc.timeZone)
        .locale(Locale(identifier: "en_US")).month(.abbreviated).day()
}
