import SwiftUI

@MainActor
struct ReportScreens {
    let reader: LocalReader
    let transactions: TransactionScreens

    func overview() -> ReportsView {
        ReportsView(model: ReportsModel(reader: reader))
    }

    @ViewBuilder
    func destination(_ route: ReportsRoute) -> some View {
        switch route {
        case .overview:
            overview()
        case .category(let selection):
            ReportCategoryView(
                model: ReportCategoryModel(reader: reader, selection: selection), screens: transactions)
        case .transactions(let selection):
            ReportCategoryTransactionsView(
                model: ReportCategoryModel(reader: reader, selection: selection), screens: transactions)
        }
    }
}
