import Foundation
import Observation

@MainActor
@Observable
final class CategoryRuleFormModel {
    var keyword: String
    var categoryId: String?
    private(set) var categoryGroups: [CategoryGroup] = []
    private(set) var errorMessage: String?
    private var categories: [CategoryDTO] = []

    @ObservationIgnored private let repository: CategoryRuleRepository
    @ObservationIgnored private let editing: CategoryRuleDTO?

    init(
        reader: LocalReader, repository: CategoryRuleRepository, editing: CategoryRuleDTO?,
        prefill: (keyword: String, categoryId: String?)? = nil
    ) {
        self.repository = repository
        self.editing = editing
        keyword = editing?.keyword ?? prefill?.keyword ?? ""
        categoryId = editing?.categoryId ?? prefill?.categoryId
        do {
            categories = try reader.all(CategoryDTO.self)
            let usable = CategoryRuleChoices.usable(categories, hiddenIds: try reader.hiddenCategoryIds())
            categoryGroups =
                CategoryRuleChoices.groups(usable, type: .expense) + CategoryRuleChoices.groups(usable, type: .income)
        } catch {
            errorMessage = String(localized: "errors.unexpected")
        }
    }

    var isEditing: Bool { editing != nil }

    var selectedCategory: CategoryDTO? {
        categoryId.flatMap { id in categories.first { $0.id == id } }
    }

    var selectedTypeName: String? {
        guard let category = selectedCategory else { return nil }
        let name =
            category.type == TransactionType.income.rawValue
            ? String(localized: "categories.type.income") : String(localized: "categories.type.expense")
        return name.lowercased(with: .current)
    }

    var canSave: Bool {
        !trimmedKeyword.isEmpty && selectedCategory != nil
    }

    func save() -> Bool {
        guard canSave, let categoryId = selectedCategory?.id else { return false }
        do {
            if let editing {
                try repository.update(
                    editing.id, keyword: trimmedKeyword == editing.keyword ? nil : keyword,
                    categoryId: categoryId == editing.categoryId ? nil : categoryId)
            } else {
                try repository.create(keyword: keyword, categoryId: categoryId)
            }
            errorMessage = nil
            return true
        } catch let error as CategoryRuleRepository.RepositoryError {
            errorMessage = error.errorDescription
            return false
        } catch {
            errorMessage = String(localized: "errors.unexpected")
            return false
        }
    }

    func dismissError() {
        errorMessage = nil
    }

    private var trimmedKeyword: String {
        keyword.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
