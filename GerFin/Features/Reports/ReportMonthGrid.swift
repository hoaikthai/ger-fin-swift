import SwiftUI

struct ReportMonthGrid: View {
    let model: ReportsModel
    let year: Int
    let onPick: (ReportPeriod) -> Void

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 10), count: 3)

    var body: some View {
        LazyVGrid(columns: columns, spacing: 10) {
            ForEach(1...12, id: \.self) { month in
                let period = self.period(month)
                ReportChoiceTile(
                    isPicked: model.period == period,
                    isCurrent: period == .current(.month, now: model.now, calendar: model.calendar),
                    isEnabled: MonthGrid.isSelectable(year: year, month: month, now: model.now, calendar: model.calendar),
                    showsDot: true,
                    identifier: "reports.sheet.option.\(month - 1)",
                    action: { onPick(period) }
                ) {
                    Text(model.calendar.shortMonthSymbols[month - 1])
                        .font(.body.weight(model.period == period ? .bold : .regular))
                }
            }
        }
    }

    private func period(_ month: Int) -> ReportPeriod {
        let start = model.calendar.date(from: DateComponents(year: year, month: month, day: 1))!
        return .containing(start, kind: .month, calendar: model.calendar)
    }
}
