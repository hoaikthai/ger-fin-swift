import SwiftUI

@MainActor
struct BudgetScreens {
    let reader: LocalReader
    let budgets: BudgetRepository

    func form(_ editing: BudgetSeries?) -> BudgetFormView {
        BudgetFormView(model: BudgetFormModel(reader: reader, repository: budgets, editing: editing))
    }

    func list() -> BudgetListView {
        BudgetListView(model: BudgetListModel(reader: reader), form: form)
    }
}
