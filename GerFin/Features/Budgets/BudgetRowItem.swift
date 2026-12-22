import Foundation

enum BudgetSectionKind: CaseIterable {
    case overall, monthly, yearly, custom, ended
}

struct BudgetRowItem: Identifiable, Equatable {
    var id: String { series.id }
    let series: BudgetSeries
    let name: String
    let progress: BudgetProgress?
}

struct BudgetSection: Identifiable {
    var id: BudgetSectionKind { kind }
    let kind: BudgetSectionKind
    let rows: [BudgetRowItem]
}
