import SwiftUI

struct ReportChangeText: View {
    let change: Double?
    let comparison: String
    let isIncome: Bool

    var body: some View {
        if let change {
            let percent = Self.percent(change)
            if percent == 0 {
                Text("reports.same \(comparison)")
                    .foregroundStyle(.secondary)
            } else {
                let isUp = change > 0
                Group {
                    if isUp {
                        Text("reports.change.up \(percent) \(comparison)")
                    } else {
                        Text("reports.change.down \(percent) \(comparison)")
                    }
                }
                .foregroundStyle(Self.color(isUp: isUp, isIncome: isIncome))
            }
        }
    }

    static func percent(_ change: Double) -> Int {
        Int((abs(change) * 100).rounded())
    }

    static func color(isUp: Bool, isIncome: Bool) -> Color {
        isUp == isIncome ? AppColors.income : AppColors.expense
    }

    static func spoken(change: Double?, comparison: String) -> String? {
        guard let change else { return nil }
        let percent = percent(change)
        if percent == 0 { return String(localized: "reports.same \(comparison)") }
        let format =
            change > 0
            ? String(localized: "reports.spoken.up \(percent) \(comparison)")
            : String(localized: "reports.spoken.down \(percent) \(comparison)")
        return format
    }

    static func comparisonName(_ period: ReportPeriod, calendar: Calendar) -> String {
        if period.kind == .custom {
            return String(localized: "reports.previousDays \(period.dayCount(calendar: calendar))")
        }
        return period.comparisonName(calendar: calendar, locale: .current)
    }
}
