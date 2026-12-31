import AppIntents
import Foundation

struct CategoryEntity: AppEntity {
    struct CategoryQuery: EntityQuery {
        @Dependency var services: ShortcutServices

        @MainActor
        func entities(for identifiers: [CategoryEntity.ID]) async throws -> [CategoryEntity] {
            CategoryEntity.entities(for: identifiers, in: try services.reader.all(CategoryDTO.self))
        }

        @MainActor
        func suggestedEntities() async throws -> [CategoryEntity] {
            CategoryEntity.listed(
                try services.reader.all(CategoryDTO.self), hiddenIds: try services.reader.hiddenCategoryIds())
        }
    }

    static var typeDisplayRepresentation: TypeDisplayRepresentation {
        TypeDisplayRepresentation(name: "shortcuts.entity.category")
    }

    static var defaultQuery: CategoryQuery { CategoryQuery() }

    let id: String
    let name: String
    let icon: String
    let type: String

    init(_ category: CategoryDTO) {
        id = category.id
        name = category.name
        icon = EmojiIcon.category(category)
        type = category.type
    }

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(
            title: "\(icon) \(name)",
            subtitle: type == TransactionType.income.rawValue ? "categories.type.income" : "categories.type.expense")
    }

    @MainActor
    static func listed(_ categories: [CategoryDTO], hiddenIds: Set<String>) -> [CategoryEntity] {
        categories
            .filter { !hiddenIds.contains($0.id) && !$0.isSystemCategory }
            .sorted {
                if $0.type != $1.type { return $0.type == TransactionType.expense.rawValue }
                return $0.name.localizedStandardCompare($1.name) == .orderedAscending
            }
            .map(CategoryEntity.init)
    }

    static func entities(for ids: [String], in categories: [CategoryDTO]) -> [CategoryEntity] {
        let byId = Dictionary(categories.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return ids.compactMap { byId[$0].map(CategoryEntity.init) }
    }
}
