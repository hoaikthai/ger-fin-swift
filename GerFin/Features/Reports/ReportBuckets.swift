import Foundation

struct ReportBuckets: Equatable, Sendable {
    let unit: BucketUnit
    let ranges: [Range<Date>]
    let highlightsLast: Bool
    let previousYear: [Range<Date>]?

    var earliestStart: Date {
        let starts = (ranges + (previousYear ?? [])).map(\.lowerBound)
        return starts.min() ?? .distantPast
    }

    static func make(for period: ReportPeriod, size: TrendSize, calendar: Calendar) -> ReportBuckets {
        switch period.kind {
        case .week:
            return series(.week, period, count: size == .short ? 8 : 16, calendar)
        case .month:
            return series(.month, period, count: size == .short ? 6 : 12, calendar)
        case .quarter:
            return series(.quarter, period, count: size == .short ? 4 : 8, calendar)
        case .year:
            return year(period, calendar)
        case .custom:
            return custom(period, calendar)
        }
    }

    private static func series(
        _ unit: BucketUnit, _ period: ReportPeriod, count: Int, _ calendar: Calendar
    ) -> ReportBuckets {
        var periods = [period]
        while periods.count < count {
            periods.append(periods[periods.count - 1].previous(calendar: calendar))
        }
        let ranges = periods.reversed().map { $0.start..<$0.end }
        return ReportBuckets(unit: unit, ranges: ranges, highlightsLast: true, previousYear: nil)
    }

    private static func year(_ period: ReportPeriod, _ calendar: Calendar) -> ReportBuckets {
        let previous = period.previous(calendar: calendar)
        return ReportBuckets(
            unit: .month,
            ranges: months(in: period.start, calendar),
            highlightsLast: false,
            previousYear: months(in: previous.start, calendar))
    }

    private static func months(in yearStart: Date, _ calendar: Calendar) -> [Range<Date>] {
        (0..<12).map { offset in
            let start = calendar.date(byAdding: .month, value: offset, to: yearStart)!
            let end = calendar.date(byAdding: .month, value: 1, to: start)!
            return start..<end
        }
    }

    private static func custom(_ period: ReportPeriod, _ calendar: Calendar) -> ReportBuckets {
        let days = period.dayCount(calendar: calendar)
        let unit: BucketUnit = days <= 31 ? .day : (days <= 182 ? .week : .month)
        var ranges: [Range<Date>] = []
        var cursor = period.start
        while cursor < period.end {
            let upper = unitEnd(unit, containing: cursor, calendar)
            ranges.append(cursor..<min(upper, period.end))
            cursor = upper
        }
        return ReportBuckets(unit: unit, ranges: ranges, highlightsLast: false, previousYear: nil)
    }

    private static func unitEnd(_ unit: BucketUnit, containing date: Date, _ calendar: Calendar) -> Date {
        let component: Calendar.Component
        switch unit {
        case .day: component = .day
        case .week: component = .weekOfYear
        case .month, .quarter: component = .month
        }
        return calendar.dateInterval(of: component, for: date)!.end
    }
}
