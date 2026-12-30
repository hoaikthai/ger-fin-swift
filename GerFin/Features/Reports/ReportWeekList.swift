import SwiftUI

struct ReportWeekList: View {
    let model: ReportsModel
    let anchor: Date
    let onPick: (ReportPeriod) -> Void

    private var weeks: [ReportPeriod] {
        let calendar = model.calendar
        guard let month = calendar.dateInterval(of: .month, for: anchor) else { return [] }
        var result: [ReportPeriod] = []
        var week = ReportPeriod.containing(month.start, kind: .week, calendar: calendar)
        while week.start < month.end, week.start <= model.now {
            result.append(week)
            week = week.next(calendar: calendar)
        }
        return result
    }

    private var currentWeek: ReportPeriod {
        .current(.week, now: model.now, calendar: model.calendar)
    }

    var body: some View {
        VStack(spacing: 8) {
            ForEach(Array(weeks.enumerated()), id: \.element) { index, week in
                ReportChoiceTile(
                    isPicked: model.period == week, isCurrent: false, isEnabled: true, showsDot: false,
                    identifier: "reports.sheet.option.\(index)",
                    action: { onPick(week) }
                ) {
                    HStack {
                        Text(week.title(calendar: model.calendar, locale: .current))
                            .font(.body.weight(model.period == week ? .bold : .regular))
                        Spacer()
                        Text("reports.sheet.weekNumber \(model.calendar.component(.weekOfYear, from: week.start))")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        if week == currentWeek {
                            Text("reports.sheet.thisWeekMark")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(AppColors.primary)
                        }
                    }
                    .padding(.horizontal, 14)
                }
            }
        }
    }
}
