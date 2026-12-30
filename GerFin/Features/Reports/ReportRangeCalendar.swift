import SwiftUI

struct ReportRangeCalendar: View {
    let model: ReportsModel
    let onApply: (ReportPeriod) -> Void

    @State private var draft: ReportRangeDraft
    @State private var month: Date

    init(model: ReportsModel, onApply: @escaping (ReportPeriod) -> Void) {
        self.model = model
        self.onApply = onApply
        let calendar = model.calendar
        var draft = ReportRangeDraft()
        if model.period.kind == .custom {
            draft.from = model.period.start
            draft.to = calendar.date(byAdding: .day, value: -1, to: model.period.end)
        }
        _draft = State(initialValue: draft)
        _month = State(initialValue: calendar.dateInterval(of: .month, for: draft.from ?? model.now)!.start)
    }

    private var calendar: Calendar { model.calendar }
    private var isPickingEnd: Bool { draft.from != nil && draft.to == nil }

    private var monthTitle: String {
        month.formatted(Self.style(calendar).month(.wide).year())
    }

    var body: some View {
        VStack(spacing: 14) {
            HStack(spacing: 12) {
                field("reports.sheet.from", date: draft.from, isActive: !isPickingEnd)
                field("reports.sheet.to", date: draft.to, isActive: isPickingEnd)
            }
            ReportStepperRow(
                title: monthTitle,
                canGoBack: month > firstOfMonth(model.oldestDate),
                canGoNext: month < firstOfMonth(model.now),
                onPrevious: { shift(-1) },
                onNext: { shift(1) })
            weekdayHeader
            grid
            summary
            Button {
                if let period = draft.period(calendar: calendar) { onApply(period) }
            } label: {
                Text("reports.sheet.apply")
                    .font(.headline)
                    .frame(maxWidth: .infinity, minHeight: 48)
            }
            .buttonStyle(.borderedProminent)
            .tint(AppColors.primary)
            .disabled(draft.period(calendar: calendar) == nil)
            .accessibilityIdentifier("reports.sheet.apply")
        }
    }

    private func field(_ title: LocalizedStringKey, date: Date?, isActive: Bool) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(date.map { $0.formatted(Self.style(calendar).month(.abbreviated).day().year()) } ?? "–")
                .font(.body.weight(.semibold))
        }
        .padding(.horizontal, 12)
        .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 12).fill(AppColors.fieldFill))
        .overlay {
            if isActive {
                RoundedRectangle(cornerRadius: 12).strokeBorder(AppColors.primary, lineWidth: 2)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var weekdayHeader: some View {
        let symbols = calendar.veryShortStandaloneWeekdaySymbols
        let offset = calendar.firstWeekday - 1
        return HStack(spacing: 0) {
            ForEach(0..<7, id: \.self) { index in
                Text(symbols[(index + offset) % 7])
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity)
            }
        }
        .accessibilityHidden(true)
    }

    private var grid: some View {
        let cells = cellDays
        return LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: 7), spacing: 4) {
            ForEach(Array(cells.enumerated()), id: \.offset) { _, day in
                if let day {
                    dayCell(day)
                } else {
                    Color.clear.frame(height: 40)
                }
            }
        }
    }

    private var cellDays: [Date?] {
        let first = month
        let weekday = calendar.component(.weekday, from: first)
        let leading = (weekday - calendar.firstWeekday + 7) % 7
        let count = calendar.range(of: .day, in: .month, for: first)?.count ?? 30
        let days = (0..<count).map { calendar.date(byAdding: .day, value: $0, to: first) }
        return Array(repeating: nil, count: leading) + days
    }

    private func dayCell(_ day: Date) -> some View {
        let isEnabled = day <= model.now
        let isEdge = day == draft.from || day == draft.to
        let inRange = isInRange(day)
        let number = calendar.component(.day, from: day)
        return Button {
            draft.tap(day, calendar: calendar)
        } label: {
            Text(String(number))
                .font(.body.weight(isEdge ? .bold : .regular))
                .foregroundStyle(isEdge ? Color.white : Color.primary)
                .frame(maxWidth: .infinity, minHeight: 40)
                .background {
                    ZStack {
                        if inRange { Rectangle().fill(AppColors.primary.opacity(0.18)) }
                        if isEdge { Circle().fill(AppColors.primary) }
                    }
                }
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
        .opacity(isEnabled ? 1 : 0.3)
        .accessibilityIdentifier("reports.sheet.day.\(number)")
    }

    private func isInRange(_ day: Date) -> Bool {
        guard let from = draft.from else { return false }
        guard let to = draft.to else { return day == from }
        return day >= from && day <= to
    }

    private var summary: some View {
        Group {
            if let count = draft.dayCount(calendar: calendar) {
                Text("reports.sheet.days \(count)")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(AppColors.primary)
            } else {
                Text("reports.sheet.customHint")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
        .accessibilityIdentifier("reports.sheet.summary")
    }

    private func firstOfMonth(_ date: Date) -> Date {
        calendar.dateInterval(of: .month, for: date)!.start
    }

    private func shift(_ value: Int) {
        month = calendar.date(byAdding: .month, value: value, to: month) ?? month
    }

    private static func style(_ calendar: Calendar) -> Date.FormatStyle {
        Date.FormatStyle(locale: .current, calendar: calendar, timeZone: calendar.timeZone)
    }
}
