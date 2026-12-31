import Foundation
import Observation

@MainActor
@Observable
final class CategoryRuleListModel {
    struct Row: Identifiable, Equatable {
        let id: String
        let keyword: String
        let categoryName: String
        let categoryIcon: String?
        let categoryType: TransactionType?
        let isBroken: Bool
    }

    private(set) var rows: [Row] = []
    private(set) var expenseFallback: CategoryDTO?
    private(set) var incomeFallback: CategoryDTO?
    private(set) var errorMessage: String?
    private var usableCategories: [CategoryDTO] = []
    private var storedRules: [CategoryRuleDTO] = []

    @ObservationIgnored private let reader: LocalReader
    @ObservationIgnored private let rules: CategoryRuleRepository
    @ObservationIgnored private let settings: SettingsRepository

    init(reader: LocalReader, rules: CategoryRuleRepository, settings: SettingsRepository) {
        self.reader = reader
        self.rules = rules
        self.settings = settings
    }

    var revision: Int { reader.revision }

    func load() {
        do {
            let categories = try reader.all(CategoryDTO.self)
            let hiddenIds = try reader.hiddenCategoryIds()
            let byId = Dictionary(categories.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
            let usable = CategoryRuleChoices.usable(categories, hiddenIds: hiddenIds)
            let usableIds = Set(usable.map(\.id))
            let loaded = try reader.categoryRules()
            rows =
                loaded
                .map { rule in
                    let category = byId[rule.categoryId]
                    return Row(
                        id: rule.id, keyword: rule.keyword, categoryName: category?.name ?? String(localized: "rules.deleted"),
                        categoryIcon: category.map(EmojiIcon.category),
                        categoryType: category.flatMap { TransactionType(rawValue: $0.type) },
                        isBroken: !usableIds.contains(rule.categoryId))
                }
                .sorted { $0.keyword.localizedCaseInsensitiveCompare($1.keyword) == .orderedAscending }
            storedRules = loaded
            usableCategories = usable
            let row = try reader.settings()
            expenseFallback = CategoryRuleChoices.fallback(
                row?.ruleExpenseCategoryId, type: .expense, in: usableCategories)
            incomeFallback = CategoryRuleChoices.fallback(row?.ruleIncomeCategoryId, type: .income, in: usableCategories)
        } catch {
            errorMessage = String(localized: "errors.unexpected")
        }
    }

    func rule(_ id: String) -> CategoryRuleDTO? {
        storedRules.first { $0.id == id }
    }

    func fallbackGroups(for type: TransactionType) -> [CategoryGroup] {
        CategoryRuleChoices.groups(usableCategories, type: type)
    }

    func delete(_ id: String) {
        perform { try rules.delete(id) }
    }

    func setFallback(_ categoryId: String?, for type: TransactionType) {
        let current = type == .expense ? expenseFallback : incomeFallback
        guard categoryId != current?.id else { return }
        perform { try settings.setRuleFallback(categoryId, for: type) }
    }

    func dismissError() {
        errorMessage = nil
    }

    private func perform(_ action: () throws -> Void) {
        do {
            try action()
            errorMessage = nil
        } catch let error as CategoryRuleRepository.RepositoryError {
            errorMessage = error.errorDescription
        } catch {
            errorMessage = String(localized: "errors.unexpected")
        }
        load()
    }
}
