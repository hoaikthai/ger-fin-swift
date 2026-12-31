enum CategoryRuleSheetRoute: Identifiable {
    case new
    case edit(CategoryRuleDTO)

    var id: String {
        switch self {
        case .new: "new"
        case .edit(let rule): rule.id
        }
    }

    var rule: CategoryRuleDTO? {
        switch self {
        case .new: nil
        case .edit(let rule): rule
        }
    }
}
