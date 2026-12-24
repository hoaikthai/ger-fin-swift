import Charts
import SwiftUI

struct SpendingCard: View {
    let insights: SpendingInsights
    let currency: String

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("dashboard.spending.title")
                .font(.headline)

            VStack(alignment: .leading, spacing: 4) {
                Text("dashboard.spending.thisMonth")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text(Formatters.currency(insights.monthToDate, code: currency, approximate: insights.isApproximate))
                    .font(.title2.bold())
                comparison
                    .font(.subheadline)
            }

            Chart {
                ForEach(insights.months, id: \.start) { month in
                    BarMark(
                        x: .value(Text("dashboard.spending.chartMonth"), month.start, unit: .month),
                        y: .value(Text("dashboard.spending.chartAmount"), month.total)
                    )
                    .foregroundStyle(month.isCurrent ? AppColors.primary : AppColors.primary.opacity(0.35))
                }
                RuleMark(y: .value(Text("dashboard.spending.average"), insights.averageOfFullMonths))
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 3]))
                    .foregroundStyle(.secondary)
                    .annotation(position: .top, alignment: .leading) {
                        Text("dashboard.spending.average").font(.caption2).foregroundStyle(.secondary)
                    }
            }
            .chartXAxis {
                AxisMarks(values: .stride(by: .month)) { _ in
                    AxisValueLabel(format: .dateTime.month(.abbreviated))
                }
            }
            .chartYAxis(.hidden)
            .frame(height: 140)

            if !insights.movers.isEmpty {
                Text("dashboard.spending.movers")
                    .font(.subheadline.weight(.medium))
                ForEach(insights.movers, id: \.category) { mover in
                    HStack {
                        Text(mover.category)
                        Spacer()
                        Text(Formatters.signedCurrency(mover.change, code: currency, positive: mover.change > 0))
                            .foregroundStyle(mover.change > 0 ? AppColors.expense : AppColors.income)
                    }
                    .font(.footnote)
                }
            }

            projection
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        .cardStyle()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("dashboard.spending")
    }

    @ViewBuilder
    private var comparison: some View {
        if let ratio = insights.changeRatio {
            let percent = abs(ratio).formatted(.percent.precision(.fractionLength(0)))
            if ratio <= 0 {
                Label("dashboard.spending.less \(percent)", systemImage: "arrow.down")
                    .foregroundStyle(AppColors.income)
            } else {
                Label("dashboard.spending.more \(percent)", systemImage: "arrow.up")
                    .foregroundStyle(AppColors.expense)
            }
        } else {
            Text("dashboard.spending.noComparison")
                .foregroundStyle(.secondary)
        }
    }

    @ViewBuilder
    private var projection: some View {
        if let projection = insights.projection {
            VStack(alignment: .leading, spacing: 2) {
                Text("dashboard.spending.projection \(Formatters.currency(projection.total, code: currency))")
                Text("dashboard.spending.lastMonth \(Formatters.currency(projection.lastMonthTotal, code: currency))")
                if let budget = projection.budget {
                    let difference = projection.total - budget
                    if difference > 0 {
                        Text("dashboard.spending.overBudget \(Formatters.currency(difference, code: currency))")
                            .foregroundStyle(AppColors.expense)
                    } else {
                        Text("dashboard.spending.underBudget \(Formatters.currency(-difference, code: currency))")
                    }
                }
            }
        } else {
            Text("dashboard.spending.tooEarly")
        }
    }
}
