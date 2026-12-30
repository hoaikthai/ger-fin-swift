import SwiftUI

enum ReportKind: String, CaseIterable, Hashable, Sendable {
    case week, month, quarter, year, custom

    var label: LocalizedStringKey {
        switch self {
        case .week: "reports.kind.week"
        case .month: "reports.kind.month"
        case .quarter: "reports.kind.quarter"
        case .year: "reports.kind.year"
        case .custom: "reports.kind.custom"
        }
    }

    var thisLabel: LocalizedStringKey {
        switch self {
        case .week: "reports.sheet.thisWeek"
        case .month: "reports.sheet.thisMonth"
        case .quarter: "reports.sheet.thisQuarter"
        case .year: "reports.sheet.thisYear"
        case .custom: "reports.sheet.apply"
        }
    }
}
