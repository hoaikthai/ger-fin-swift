import SwiftUI

struct ReportQuarterGrid: View {
    let model: ReportsModel
    let year: Int
    let onPick: (ReportPeriod) -> Void

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 10), count: 2)

    var body: some View {
        LazyVGrid(columns: columns, spacing: 10) {
            ForEach(1...4, id: \.self) { quarter in
                let period = self.period(quarter)
                ReportChoiceTile(
                    isPicked: model.period == period,
                    isCurrent: period == .current(.quarter, now: model.now, calendar: model.calendar),
                    isEnabled: period.start <= model.now,
                    showsDot: true,
                    identifier: "reports.sheet.option.\(quarter - 1)",
                    action: { onPick(period) }
                ) {
                    VStack(spacing: 2) {
                        Text("reports.quarter.short \(quarter)")
                            .font(.body.weight(model.period == period ? .bold : .regular))
                        Text(months(quarter))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
    }

    private func period(_ quarter: Int) -> ReportPeriod {
        let start = model.calendar.date(from: DateComponents(year: year, month: (quarter - 1) * 3 + 1, day: 1))!
        return .containing(start, kind: .quarter, calendar: model.calendar)
    }

    private func months(_ quarter: Int) -> String {
        let symbols = model.calendar.shortMonthSymbols
        return "\(symbols[(quarter - 1) * 3]) – \(symbols[(quarter - 1) * 3 + 2])"
    }
}
