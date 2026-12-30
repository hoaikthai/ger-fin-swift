import Foundation

struct ReportPeriod: Hashable, Sendable {
    let kind: ReportKind
    let start: Date
    let end: Date

    static func current(_ kind: ReportKind, now: Date, calendar: Calendar) -> ReportPeriod {
        containing(now, kind: kind, calendar: calendar)
    }

    static func containing(_ date: Date, kind: ReportKind, calendar: Calendar) -> ReportPeriod {
        precondition(kind != .custom, "A custom period has no container")
        let interval: DateInterval?
        switch kind {
        case .week:
            interval = calendar.dateInterval(of: .weekOfYear, for: date)
        case .year:
            interval = calendar.dateInterval(of: .year, for: date)
        case .quarter:
            let parts = calendar.dateComponents([.year, .month], from: date)
            let firstMonth = ((parts.month! - 1) / 3) * 3 + 1
            let start = calendar.date(from: DateComponents(year: parts.year, month: firstMonth, day: 1))!
            let end = calendar.date(byAdding: .month, value: 3, to: start)!
            interval = DateInterval(start: start, end: end)
        case .month:
            interval = calendar.dateInterval(of: .month, for: date)
        case .custom:
            preconditionFailure("A custom period has no container")
        }
        return ReportPeriod(kind: kind, start: interval!.start, end: interval!.end)
    }

    static func custom(from: Date, to: Date, calendar: Calendar) -> ReportPeriod {
        let first = calendar.startOfDay(for: min(from, to))
        let last = calendar.startOfDay(for: max(from, to))
        let end = calendar.date(byAdding: .day, value: 1, to: last)!
        return ReportPeriod(kind: .custom, start: first, end: end)
    }

    func dayCount(calendar: Calendar) -> Int {
        calendar.dateComponents([.day], from: start, to: end).day ?? 0
    }

    func previous(calendar: Calendar) -> ReportPeriod {
        if kind == .custom { return shifted(by: -dayCount(calendar: calendar), calendar: calendar) }
        let lastDay = calendar.date(byAdding: .day, value: -1, to: start)!
        return Self.containing(lastDay, kind: kind, calendar: calendar)
    }

    func next(calendar: Calendar) -> ReportPeriod {
        if kind == .custom { return shifted(by: dayCount(calendar: calendar), calendar: calendar) }
        return Self.containing(end, kind: kind, calendar: calendar)
    }

    func next(now: Date, calendar: Calendar) -> ReportPeriod {
        let following = next(calendar: calendar)
        guard kind == .custom else { return following }
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now))!
        return ReportPeriod(kind: kind, start: following.start, end: min(following.end, tomorrow))
    }

    func hasNext(now: Date, calendar: Calendar) -> Bool {
        if kind == .custom {
            let tomorrow = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now))!
            return end < tomorrow
        }
        return next(calendar: calendar).start <= now
    }

    func figureRange(now: Date, calendar: Calendar) -> Range<Date> {
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now))!
        return start..<max(start, min(end, tomorrow))
    }

    func comparisonRange(now: Date, calendar: Calendar) -> Range<Date> {
        let previous = previous(calendar: calendar)
        let figures = figureRange(now: now, calendar: calendar)
        guard kind != .custom, start <= now, now < end else { return previous.start..<previous.end }
        let elapsed = calendar.dateComponents([.day], from: start, to: figures.upperBound).day ?? 0
        let matching = calendar.date(byAdding: .day, value: elapsed, to: previous.start)!
        return previous.start..<min(previous.end, matching)
    }

    func title(calendar: Calendar, locale: Locale) -> String {
        switch kind {
        case .month:
            return start.formatted(Self.style(calendar, locale).month(.wide).year())
        case .quarter:
            let parts = calendar.dateComponents([.year, .month], from: start)
            let quarter = (parts.month! - 1) / 3 + 1
            let format = String(localized: "reports.quarter %lld %lld", locale: locale)
            return String(format: format, quarter, parts.year!)
        case .year:
            return start.formatted(Self.style(calendar, locale).year())
        case .week:
            return monthDayRange(calendar, locale)
        case .custom:
            return interval(calendar, locale) { $0.month(.abbreviated).day().year() }
        }
    }

    func comparisonName(calendar: Calendar, locale: Locale) -> String {
        let previous = previous(calendar: calendar)
        switch kind {
        case .month:
            return previous.start.formatted(Self.style(calendar, locale).month(.abbreviated))
        case .quarter:
            let parts = calendar.dateComponents([.month], from: previous.start)
            let format = String(localized: "reports.quarter.short %lld", locale: locale)
            return String(format: format, (parts.month! - 1) / 3 + 1)
        case .year:
            return previous.start.formatted(Self.style(calendar, locale).year())
        case .week, .custom:
            return previous.monthDayRange(calendar, locale)
        }
    }

    private func shifted(by days: Int, calendar: Calendar) -> ReportPeriod {
        ReportPeriod(
            kind: kind,
            start: calendar.date(byAdding: .day, value: days, to: start)!,
            end: calendar.date(byAdding: .day, value: days, to: end)!)
    }

    private func lastDay(_ calendar: Calendar) -> Date {
        calendar.date(byAdding: .day, value: -1, to: end)!
    }

    private func monthDayRange(_ calendar: Calendar, _ locale: Locale) -> String {
        let last = lastDay(calendar)
        let sameYear = calendar.component(.year, from: start) == calendar.component(.year, from: last)
        if sameYear { return interval(calendar, locale) { $0.month(.abbreviated).day() } }
        let style = Self.style(calendar, locale).month(.abbreviated).day()
        return "\(start.formatted(style)) – \(last.formatted(style))"
    }

    private func interval(
        _ calendar: Calendar, _ locale: Locale,
        _ configure: (Date.IntervalFormatStyle) -> Date.IntervalFormatStyle
    ) -> String {
        let style = Date.IntervalFormatStyle(locale: locale, calendar: calendar, timeZone: calendar.timeZone)
        let text = configure(style).format(start..<lastDay(calendar))
        return text.replacingOccurrences(of: "\u{2009}", with: " ")
    }

    private static func style(_ calendar: Calendar, _ locale: Locale) -> Date.FormatStyle {
        Date.FormatStyle(locale: locale, calendar: calendar, timeZone: calendar.timeZone)
    }
}
