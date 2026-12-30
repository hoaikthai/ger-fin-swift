import SwiftUI

struct ReportBreakdownCard: View {
    @Bindable var model: ReportsModel
    let overview: ReportOverview

    private var isIncome: Bool { model.type == .income }
    private var comparison: String { ReportChangeText.comparisonName(model.period, calendar: model.calendar) }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .firstTextBaseline) {
                Text(isIncome ? "reports.where.income" : "reports.where.spending")
                    .font(.headline)
                Spacer()
                Text(rangeText)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            Picker("reports.subcategories", selection: $model.groupsSubcategories) {
                Text("reports.subcategories.combined").tag(true)
                Text("reports.subcategories.separate").tag(false)
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("reports.subcategories")
            total
            if overview.rows.isEmpty {
                Text("reports.empty")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("reports.empty")
            } else {
                ring
                VStack(spacing: 4) {
                    ForEach(overview.rows) { row in
                        NavigationLink(value: ReportsRoute.category(model.selection(for: row.id))) {
                            ReportCategoryRowView(
                                row: row, color: ReportPalette.color(for: row.id, in: overview.slices),
                                currency: model.baseCurrency, comparison: comparison, isIncome: isIncome)
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("reports.row.\(row.id)")
                    }
                }
            }
        }
        .cardStyle()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("reports.breakdown")
    }

    private var total: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(isIncome ? "reports.earned" : "reports.spent")
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(Formatters.currency(overview.total, code: model.baseCurrency, approximate: overview.isApproximate))
                .font(.title.bold())
                .accessibilityIdentifier("reports.total")
            if overview.change != nil {
                ReportChangeText(change: overview.change, comparison: comparison, isIncome: isIncome)
                    .font(.subheadline)
            } else {
                Text("reports.noComparison")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
    }

    @ViewBuilder
    private var ring: some View {
        if let top = overview.rows.first {
            ReportRingChart(
                slices: overview.slices, topShare: top.share, topName: top.name, summary: ringSummary)
        }
    }

    private var ringSummary: String {
        overview.rows.prefix(6).map { row in
            "\(row.name) \((row.share).formatted(.percent.precision(.fractionLength(0))))"
        }.joined(separator: ", ")
    }

    private var rangeText: String {
        let period = model.period
        if period.kind == .custom {
            return String(localized: "reports.days \(period.dayCount(calendar: model.calendar))")
        }
        let last = model.calendar.date(byAdding: .day, value: -1, to: period.end)!
        let style = Date.IntervalFormatStyle(
            locale: .current, calendar: model.calendar, timeZone: model.calendar.timeZone
        ).month(.abbreviated).day()
        return style.format(period.start..<last).replacingOccurrences(of: "\u{2009}", with: " ")
    }
}
