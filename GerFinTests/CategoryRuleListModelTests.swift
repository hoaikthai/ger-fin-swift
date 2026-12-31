import Foundation
import Testing

@testable import GerFin

@MainActor
struct CategoryRuleListModelTests {
    let store: LocalStore
    let model: CategoryRuleListModel

    init() throws {
        store = try Fixtures.store()
        let writer = ChangeWriter(store: store)
        model = CategoryRuleListModel(
            reader: LocalReader(store: store), rules: CategoryRuleRepository(store: store, writer: writer),
            settings: SettingsRepository(store: store, writer: writer))
    }

    private func seed(_ rows: [any SyncDTO], settings: UserSettingsDTO = Fixtures.settings()) throws {
        try Fixtures.seed(store, rows + [settings])
        model.load()
    }

    private var categories: [CategoryDTO] {
        [
            Fixtures.category("food", name: "Food", icon: "\u{1F35C}"),
            Fixtures.category("taxi", name: "Transport"),
            Fixtures.category("salary", name: "Salary", type: "income"),
            Fixtures.category("other-in", name: "Other income", type: "income"),
        ]
    }

    @Test func rowsAreSortedByKeywordIgnoringCase() throws {
        try seed(
            categories + [
                Fixtures.categoryRule("r1", keyword: "grab", categoryId: "taxi"),
                Fixtures.categoryRule("r2", keyword: "SALARY", categoryId: "salary"),
                Fixtures.categoryRule("r3", keyword: "Grab Food", categoryId: "food"),
                Fixtures.categoryRule("r4", keyword: "Bakery", categoryId: "food"),
            ])

        #expect(model.rows.map(\.keyword) == ["Bakery", "grab", "Grab Food", "SALARY"])
        let food = try #require(model.rows.first { $0.id == "r3" })
        #expect(food.categoryName == "Food")
        #expect(food.categoryIcon == "\u{1F35C}")
        #expect(food.categoryType == .expense)
        #expect(!food.isBroken)
        #expect(model.rows.first { $0.id == "r2" }?.categoryType == .income)
    }

    @Test func flagsRulesWithDeletedOrHiddenCategory() throws {
        try seed(
            categories + [
                Fixtures.categoryRule("r1", keyword: "GRAB", categoryId: "taxi"),
                Fixtures.categoryRule("r2", keyword: "CIRCLE K", categoryId: "gone"),
                Fixtures.categoryRule("r3", keyword: "LUONG", categoryId: "salary"),
            ],
            settings: Fixtures.settings(hiddenCategoryIds: ["salary"]))

        let broken = Dictionary(uniqueKeysWithValues: model.rows.map { ($0.id, $0.isBroken) })
        #expect(broken == ["r1": false, "r2": true, "r3": true])
        let deleted = try #require(model.rows.first { $0.id == "r2" })
        #expect(deleted.categoryIcon == nil)
        #expect(deleted.categoryName == String(localized: "rules.deleted"))
        #expect(deleted.categoryType == nil)
    }

    @Test func flagsRulesWithSystemCategory() throws {
        try seed(
            categories + [
                Fixtures.category("loan", name: DebtKind.lent.categoryName, isDefault: true),
                Fixtures.categoryRule("r1", keyword: "GRAB", categoryId: "taxi"),
                Fixtures.categoryRule("r2", keyword: "LOAN", categoryId: "loan"),
            ])

        let broken = Dictionary(uniqueKeysWithValues: model.rows.map { ($0.id, $0.isBroken) })
        #expect(broken == ["r1": false, "r2": true])
    }

    @Test func readsFallbacksFromSettings() throws {
        var settings = Fixtures.settings()
        settings.ruleExpenseCategoryId = "food"
        settings.ruleIncomeCategoryId = "other-in"
        try seed(categories, settings: settings)

        #expect(model.expenseFallback?.id == "food")
        #expect(model.incomeFallback?.id == "other-in")
    }

    @Test func fallbackOnDeletedOrHiddenCategoryShowsAsNotSet() throws {
        var settings = Fixtures.settings(hiddenCategoryIds: ["other-in"])
        settings.ruleExpenseCategoryId = "gone"
        settings.ruleIncomeCategoryId = "other-in"
        try seed(categories, settings: settings)

        #expect(model.expenseFallback == nil)
        #expect(model.incomeFallback == nil)
    }

    @Test func setFallbackQueuesSettingsChange() throws {
        try seed(categories)

        model.setFallback("taxi", for: .expense)

        #expect(model.expenseFallback?.id == "taxi")
        #expect(model.errorMessage == nil)
        let change = try #require(try store.changes().last)
        #expect(change.changeTarget == .userSettings)
        let body = try change.payloadValue()
        #expect(body["ruleExpenseCategoryId"] == .string("taxi"))

        model.setFallback(nil, for: .expense)

        #expect(model.expenseFallback == nil)
    }

    @Test func settingTheSameFallbackQueuesNothing() throws {
        var settings = Fixtures.settings()
        settings.ruleExpenseCategoryId = "food"
        try seed(categories, settings: settings)

        model.setFallback("food", for: .expense)

        #expect(try store.changes().isEmpty)
        #expect(model.expenseFallback?.id == "food")
    }

    @Test func fallbackGroupsAreLimitedToTheType() throws {
        try seed(
            categories + [
                Fixtures.category("hidden-in", name: "Hidden", type: "income"),
                Fixtures.category(
                    "transfer-in", name: TransactionRepository.incomingTransferCategory, type: "income",
                    isDefault: true),
            ],
            settings: Fixtures.settings(hiddenCategoryIds: ["hidden-in"]))

        let ids = model.fallbackGroups(for: .income).flatMap { [$0.parent.id] + $0.children.map(\.id) }
        #expect(Set(ids) == ["salary", "other-in"])
    }

    @Test func deleteRemovesTheRow() throws {
        try seed(
            categories + [
                Fixtures.categoryRule("r1", keyword: "GRAB", categoryId: "taxi"),
                Fixtures.categoryRule("r2", keyword: "BE", categoryId: "taxi"),
            ])

        model.delete("r1")

        #expect(model.rows.map(\.id) == ["r2"])
        #expect(try store.changes().last?.changeKind == .delete)
    }

    @Test func deleteMissingRuleShowsError() throws {
        try seed(categories)

        model.delete("missing")

        #expect(model.errorMessage == String(localized: "rules.error.notFound"))
    }
}
