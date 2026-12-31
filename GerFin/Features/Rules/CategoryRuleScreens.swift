import SwiftUI

@MainActor
struct CategoryRuleScreens {
    let reader: LocalReader
    let rules: CategoryRuleRepository
    let settings: SettingsRepository

    func list() -> CategoryRuleListView {
        CategoryRuleListView(
            model: CategoryRuleListModel(reader: reader, rules: rules, settings: settings),
            form: { form(editing: $0, prefill: nil) })
    }

    func form(editing: CategoryRuleDTO?, prefill: (keyword: String, categoryId: String?)?) -> CategoryRuleFormView {
        CategoryRuleFormView(
            model: CategoryRuleFormModel(reader: reader, repository: rules, editing: editing, prefill: prefill))
    }
}
