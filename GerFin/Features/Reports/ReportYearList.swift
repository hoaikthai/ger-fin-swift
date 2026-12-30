import SwiftUI

struct ReportYearList: View {
    let model: ReportsModel
    let years: ClosedRange<Int>
    let onPick: (ReportPeriod) -> Void

    var body: some View {
        VStack(spacing: 8) {
            ForEach(Array(years.reversed().enumerated()), id: \.element) { index, year in
                let period = self.period(year)
                ReportChoiceTile(
                    isPicked: model.period == period,
                    isCurrent: period == .current(.year, now: model.now, calendar: model.calendar),
                    isEnabled: true,
                    showsDot: true,
                    identifier: "reports.sheet.option.\(index)",
                    action: { onPick(period) }
                ) {
                    Text(String(year))
                        .font(.body.weight(model.period == period ? .bold : .regular))
                }
            }
        }
    }

    private func period(_ year: Int) -> ReportPeriod {
        let start = model.calendar.date(from: DateComponents(year: year, month: 1, day: 1))!
        return .containing(start, kind: .year, calendar: model.calendar)
    }
}
