import SwiftUI

struct ReportPeriodSheet: View {
    let model: ReportsModel
    @Environment(\.dismiss) private var dismiss
    @State private var kind: ReportKind
    @State private var anchor: Date

    init(model: ReportsModel) {
        self.model = model
        _kind = State(initialValue: model.period.kind)
        _anchor = State(initialValue: model.period.start)
    }

    private var calendar: Calendar { model.calendar }
    private var year: Int { calendar.component(.year, from: anchor) }
    private var years: ClosedRange<Int> {
        MonthGrid.years(oldest: model.oldestDate, now: model.now, calendar: calendar)
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                header
                Picker("reports.sheet.kind", selection: $kind) {
                    ForEach(ReportKind.allCases, id: \.self) { kind in
                        Text(kind.label).tag(kind)
                    }
                }
                .pickerStyle(.segmented)
                .accessibilityIdentifier("reports.sheet.kind")
                content
            }
            .padding(20)
        }
        .presentationDetents([.medium, .large])
    }

    @ViewBuilder
    private var content: some View {
        switch kind {
        case .week:
            ReportStepperRow(
                title: anchor.formatted(Self.style(calendar).month(.wide).year()),
                canGoBack: monthStart(anchor) > monthStart(model.oldestDate),
                canGoNext: monthStart(anchor) < monthStart(model.now),
                onPrevious: { shift(.month, -1) },
                onNext: { shift(.month, 1) })
            ReportWeekList(model: model, anchor: anchor, onPick: pick)
            thisButton
        case .month:
            yearRow
            ReportMonthGrid(model: model, year: year, onPick: pick)
            thisButton
        case .quarter:
            yearRow
            ReportQuarterGrid(model: model, year: year, onPick: pick)
            thisButton
        case .year:
            ReportYearList(model: model, years: years, onPick: pick)
            thisButton
        case .custom:
            ReportRangeCalendar(model: model, onApply: pick)
        }
    }

    private var yearRow: some View {
        ReportStepperRow(
            title: String(year),
            canGoBack: year > years.lowerBound,
            canGoNext: year < years.upperBound,
            onPrevious: { shift(.year, -1) },
            onNext: { shift(.year, 1) })
    }

    private var thisButton: some View {
        Button {
            pick(.current(kind, now: model.now, calendar: calendar))
        } label: {
            Text(kind.thisLabel)
                .font(.headline)
                .frame(maxWidth: .infinity, minHeight: 48)
        }
        .buttonStyle(.bordered)
        .tint(AppColors.primary)
        .accessibilityIdentifier("reports.sheet.this")
    }

    private var header: some View {
        HStack {
            Text("reports.sheet.title")
                .font(.title3.weight(.semibold))
            Spacer()
            Button {
                dismiss()
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .font(.title2)
                    .foregroundStyle(.secondary)
            }
            .accessibilityLabel(Text("common.close"))
            .accessibilityIdentifier("reports.sheet.close")
        }
    }

    private func pick(_ period: ReportPeriod) {
        model.select(period)
        dismiss()
    }

    private func shift(_ component: Calendar.Component, _ value: Int) {
        anchor = calendar.date(byAdding: component, value: value, to: anchor) ?? anchor
    }

    private func monthStart(_ date: Date) -> Date {
        calendar.dateInterval(of: .month, for: date)!.start
    }

    private static func style(_ calendar: Calendar) -> Date.FormatStyle {
        Date.FormatStyle(locale: .current, calendar: calendar, timeZone: calendar.timeZone)
    }
}
