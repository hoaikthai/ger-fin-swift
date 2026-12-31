import Foundation

@MainActor
enum CategoryRuleChoices {
    static func usable(_ categories: [CategoryDTO], hiddenIds: Set<String>) -> [CategoryDTO] {
        categories.filter { !$0.isSystemCategory && !hiddenIds.contains($0.id) }
    }

    static func fallback(_ id: String?, type: TransactionType, in usable: [CategoryDTO]) -> CategoryDTO? {
        guard let id else { return nil }
        return usable.first { $0.id == id && $0.type == type.rawValue }
    }

    static func groups(_ categories: [CategoryDTO], type: TransactionType) -> [CategoryGroup] {
        CategorySuggestions.groups(categories.filter { $0.type == type.rawValue }, usage: [:])
    }
}
