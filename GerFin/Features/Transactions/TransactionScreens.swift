import SwiftUI

@MainActor
struct TransactionScreens {
    let reader: LocalReader
    let repository: TransactionRepository
    var recurring: RecurringRepository?
    var rules: CategoryRuleScreens?

    func sheet(_ route: TransactionSheetRoute) -> TransactionSheet {
        TransactionSheet(route: route, reader: reader, repository: repository, recurring: recurring, ruleForm: ruleForm)
    }

    private var ruleForm: ((String, String?) -> CategoryRuleFormView)? {
        guard let rules else { return nil }
        return { keyword, categoryId in rules.form(editing: nil, prefill: (keyword, categoryId)) }
    }

    func list() -> TransactionListView {
        TransactionListView(model: TransactionListModel(reader: reader, repository: repository), sheet: sheet)
    }
}
