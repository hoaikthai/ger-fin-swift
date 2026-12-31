import Foundation
import Testing

@testable import GerFin

@MainActor
struct CategoryRuleFormModelTests {
    let store: LocalStore
    let repository: CategoryRuleRepository

    init() throws {
        store = try Fixtures.store()
        repository = CategoryRuleRepository(store: store, writer: ChangeWriter(store: store), makeId: { "rule-new" })
        try Fixtures.seed(
            store,
            [
                Fixtures.category("food", name: "Food"),
                Fixtures.category("taxi", name: "Transport"),
                Fixtures.category("salary", name: "Salary", type: "income"),
                Fixtures.category("hidden", name: "Hidden"),
                Fixtures.category(
                    "transfer-out", name: TransactionRepository.outgoingTransferCategory, isDefault: true),
                Fixtures.category("debt", name: "Loan", isDefault: true),
                Fixtures.categoryRule("r1", keyword: "GRAB", categoryId: "taxi"),
                Fixtures.settings(hiddenCategoryIds: ["hidden"]),
            ])
    }

    private func model(
        editing: CategoryRuleDTO? = nil, prefill: (keyword: String, categoryId: String?)? = nil
    ) -> CategoryRuleFormModel {
        CategoryRuleFormModel(
            reader: LocalReader(store: store), repository: repository, editing: editing, prefill: prefill)
    }

    private func stored(_ id: String) throws -> CategoryRuleDTO {
        try #require(try store.record(.categoryRule, id: id)).decoded(CategoryRuleDTO.self)
    }

    @Test func cannotSaveWithoutKeywordOrCategory() {
        let model = model()

        #expect(!model.canSave)
        model.keyword = "   "
        model.categoryId = "food"
        #expect(!model.canSave)
        model.keyword = "GRAB"
        model.categoryId = nil
        #expect(!model.canSave)
        model.categoryId = "food"
        #expect(model.canSave)
    }

    @Test func prefillSetsFields() {
        let model = model(prefill: (keyword: "HIGHLANDS COFFEE", categoryId: "food"))

        #expect(model.keyword == "HIGHLANDS COFFEE")
        #expect(model.categoryId == "food")
        #expect(!model.isEditing)
        #expect(model.selectedCategory?.name == "Food")
    }

    @Test func saveTrimsAndCreates() throws {
        let model = model()
        model.keyword = "  HIGHLANDS "
        model.categoryId = "food"

        #expect(model.save())

        let saved = try stored("rule-new")
        #expect(saved.keyword == "HIGHLANDS")
        #expect(saved.categoryId == "food")
        #expect(model.errorMessage == nil)
    }

    @Test func editingUpdatesTheRule() throws {
        let rule = try stored("r1")
        let model = model(editing: rule)
        #expect(model.isEditing)
        #expect(model.keyword == "GRAB")
        #expect(model.categoryId == "taxi")

        model.keyword = "GRAB FOOD"
        model.categoryId = "food"
        #expect(model.save())

        let saved = try stored("r1")
        #expect(saved.keyword == "GRAB FOOD")
        #expect(saved.categoryId == "food")
        #expect(try store.records(.categoryRule).count == 1)
    }

    @Test func editingOnlyTheCategorySendsNoKeyword() throws {
        let model = model(editing: try stored("r1"))

        model.categoryId = "food"
        #expect(model.save())

        guard case .object(let body) = try #require(try store.changes().last).payloadValue() else {
            Issue.record("payload is not an object")
            return
        }
        #expect(Set(body.keys) == ["categoryId", "clientModifiedAt"])
        #expect(body["categoryId"] == .string("food"))
    }

    @Test func cannotSaveWhenTheCategoryIsDeleted() {
        let model = model(editing: Fixtures.categoryRule("r1", keyword: "GRAB", categoryId: "gone"))

        #expect(model.categoryId == "gone")
        #expect(model.selectedCategory == nil)
        #expect(!model.canSave)
    }

    @Test func tooLongKeywordShowsError() throws {
        let model = model()
        model.keyword = String(repeating: "a", count: 101)
        model.categoryId = "food"

        #expect(!model.save())

        #expect(model.errorMessage == String(localized: "rules.error.keywordLength"))
        #expect(try store.changes().isEmpty)
    }

    @Test func pickerOffersBothTypesWithoutSystemOrHiddenCategories() {
        let model = model()

        let ids = model.categoryGroups.flatMap { [$0.parent.id] + $0.children.map(\.id) }
        #expect(Set(ids) == ["food", "taxi", "salary"])
    }
}
