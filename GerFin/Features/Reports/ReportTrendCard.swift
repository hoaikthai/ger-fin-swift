import SwiftUI

struct ReportTrendCard: View {
    @Bindable var model: ReportsModel
    let overview: ReportOverview

    private var trend: ReportTrend { overview.trend }
    private var isIncome: Bool { model.type == .income }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(isIncome ? "reports.trend.income" : "reports.trend.spending")
                    .font(.headline)
                Spacer()
                sizeSwitch
            }
            if let average = trend.average {
                VStack(alignment: .leading, spacing: 2) {
                    Text(
                        "reports.average \(Formatters.currency(average, code: model.baseCurrency)) \(unitName(trend.unit))"
                    )
                    .font(.subheadline.weight(.medium))
                    .accessibilityIdentifier("reports.average")
                    insight(average: average)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            ReportTrendChart(
                trend: trend, calendar: model.calendar, currency: model.baseCurrency,
                title: isIncome ? "reports.trend.income" : "reports.trend.spending")
        }
        .cardStyle()
        .accessibilityIdentifier("reports.trend")
    }

    @ViewBuilder
    private var sizeSwitch: some View {
        let labels = sizeLabels
        if let labels {
            Picker("reports.size", selection: $model.trendSize) {
                Text(labels.short).tag(TrendSize.short)
                Text(labels.long).tag(TrendSize.long)
            }
            .pickerStyle(.segmented)
            .frame(width: 130)
            .accessibilityIdentifier("reports.size")
        }
    }

    private var sizeLabels: (short: LocalizedStringKey, long: LocalizedStringKey)? {
        switch model.period.kind {
        case .week: ("reports.size.8w", "reports.size.16w")
        case .month: ("reports.size.6m", "reports.size.12m")
        case .quarter: ("reports.size.4q", "reports.size.8q")
        case .year, .custom: nil
        }
    }

    @ViewBuilder
    private func insight(average: Decimal) -> some View {
        if let bar = trend.bars.first(where: \.isHighlighted), average != 0 {
            let ratio = ((bar.total - average) / average).doubleValue
            let percent = ReportChangeText.percent(ratio)
            if percent == 0 {
                Text("reports.atAverage \(highlightedName)")
            } else if ratio > 0 {
                Text("reports.aboveAverage \(highlightedName) \(percent)")
            } else {
                Text("reports.belowAverage \(highlightedName) \(percent)")
            }
        } else if let highest = trend.highest {
            Text(highestLine(highest))
        }
    }

    private func highestLine(_ bar: ReportBar) -> String {
        let date = highestDate(bar)
        let amount = Formatters.currency(bar.total, code: model.baseCurrency)
        switch trend.unit {
        case .day: return String(localized: "reports.highest.day \(date) \(amount)")
        case .week: return String(localized: "reports.highest.week \(date) \(amount)")
        case .month, .quarter: return String(localized: "reports.highest.month \(date) \(amount)")
        }
    }

    private func highestDate(_ bar: ReportBar) -> String {
        let style = Date.FormatStyle(locale: .current, calendar: model.calendar, timeZone: model.calendar.timeZone)
        if trend.unit == .month || trend.unit == .quarter {
            return bar.range.lowerBound.formatted(style.month(.wide).year())
        }
        return bar.range.lowerBound.formatted(style.month(.abbreviated).day())
    }

    private var highlightedName: String {
        let period = model.period
        guard period.kind == .month else { return period.title(calendar: model.calendar, locale: .current) }
        let style = Date.FormatStyle(locale: .current, calendar: model.calendar, timeZone: model.calendar.timeZone)
        return period.start.formatted(style.month(.wide))
    }

    private func unitName(_ unit: BucketUnit) -> String {
        switch unit {
        case .day: String(localized: "reports.unit.day")
        case .week: String(localized: "reports.unit.week")
        case .month: String(localized: "reports.unit.month")
        case .quarter: String(localized: "reports.unit.quarter")
        }
    }
}
