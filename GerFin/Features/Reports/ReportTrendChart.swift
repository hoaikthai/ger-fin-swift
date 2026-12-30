import Charts
import SwiftUI

struct ReportTrendChart: View {
    let trend: ReportTrend
    let calendar: Calendar
    let currency: String
    let title: LocalizedStringKey

    private var labels: [String] { trend.bars.map(label) }

    private var shownLabels: [String] {
        let step = max(1, Int((Double(trend.bars.count) / 6).rounded(.up)))
        return trend.bars.indices.filter { $0 % step == 0 }.map { key($0) }
    }

    var body: some View {
        Chart {
            ForEach(Array(trend.bars.enumerated()), id: \.element.id) { index, bar in
                BarMark(
                    x: .value(Text("reports.chart.period"), key(index)),
                    y: .value(Text("reports.chart.amount"), bar.total.doubleValue)
                )
                .foregroundStyle(color(for: bar))
            }
            if let previous = trend.previousYear {
                ForEach(Array(previous.enumerated()), id: \.offset) { index, amount in
                    LineMark(
                        x: .value(Text("reports.chart.period"), key(index)),
                        y: .value(Text("reports.chart.previousYear"), amount.doubleValue),
                        series: .value(Text("reports.chart.previousYear"), "previous")
                    )
                    .foregroundStyle(.secondary.opacity(0.5))
                    .interpolationMethod(.monotone)
                }
            }
            if let average = trend.average, trend.bars.contains(where: \.isHighlighted) {
                RuleMark(y: .value(Text("reports.chart.average"), average.doubleValue))
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 3]))
                    .foregroundStyle(AppColors.budget)
            }
        }
        .chartXAxis {
            AxisMarks(values: shownLabels) { value in
                AxisValueLabel {
                    if let text = value.as(String.self), let index = Int(text), labels.indices.contains(index) {
                        Text(labels[index]).font(.caption2)
                    }
                }
            }
        }
        .chartYAxis(.hidden)
        .frame(height: 150)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(title))
        .accessibilityValue(Text(summary))
        .accessibilityIdentifier("reports.trend.chart")
    }

    private func key(_ index: Int) -> String { String(index) }

    private func color(for bar: ReportBar) -> Color {
        if bar.isHighlighted || !trend.bars.contains(where: \.isHighlighted) { return AppColors.primary }
        return AppColors.primary.opacity(0.35)
    }

    private func label(_ bar: ReportBar) -> String {
        let style = Date.FormatStyle(locale: .current, calendar: calendar, timeZone: calendar.timeZone)
        switch trend.unit {
        case .day: return bar.range.lowerBound.formatted(style.day())
        case .week: return bar.range.lowerBound.formatted(style.month(.abbreviated).day())
        case .month: return bar.range.lowerBound.formatted(style.month(.abbreviated))
        case .quarter:
            let month = calendar.component(.month, from: bar.range.lowerBound)
            return String(localized: "reports.quarter.short \((month - 1) / 3 + 1)")
        }
    }

    private var summary: String {
        zip(labels, trend.bars).map { "\($0), \(Formatters.currency($1.total, code: currency))" }
            .joined(separator: "; ")
    }
}
