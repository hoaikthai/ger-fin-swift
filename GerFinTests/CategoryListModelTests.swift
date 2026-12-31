import Foundation
import Testing

@testable import GerFin

@MainActor
struct CategoryListModelTests {
    let store: LocalStore
    let model: CategoryListModel

    init() throws {
        store = try Fixtures.store()
        model = CategoryListModel(reader: LocalReader(store: store))
    }

    @Test func filtersBySelectedType() throws {
        try Fixtures.seed(
            store,
            [
                Fixtures.category("a", name: "Food", type: "expense"),
                Fixtures.category("b", name: "Salary", type: "income"),
            ])

        model.reload()
        #expect(model.visible.map(\.name) == ["Food"])

        model.type = .income
        #expect(model.visible.map(\.name) == ["Salary"])
    }

    @Test func leavesOutTransferCategories() throws {
        try Fixtures.seed(
            store,
            [
                Fixtures.category("a", name: TransactionRepository.outgoingTransferCategory, isDefault: true),
                Fixtures.category("b", name: "Food"),
            ])

        model.reload()

        #expect(model.visible.map(\.name) == ["Food"])
    }

    @Test func leavesOutDebtCategoriesButKeepsUserOwnedOnes() throws {
        try Fixtures.seed(
            store,
            [
                Fixtures.category("a", name: "Loan", isDefault: true),
                Fixtures.category("b", name: "Debt repayment", isDefault: true),
                Fixtures.category("c", name: "Loan", userId: "user-1"),
                Fixtures.category("d", name: "Debt", type: "income", isDefault: true),
            ])

        model.reload()
        #expect(model.visible.map(\.id) == ["c"])

        model.type = .income
        #expect(model.visible.isEmpty)
    }

    @Test func childrenFollowParentSorted() throws {
        try Fixtures.seed(
            store,
            [
                Fixtures.category("p2", name: "Zoo"),
                Fixtures.category("p1", name: "Food"),
                Fixtures.category("c2", name: "Snacks", parentId: "p1"),
                Fixtures.category("c1", name: "Dining", parentId: "p1"),
            ])

        model.reload()

        #expect(model.visible.map(\.name) == ["Food", "Dining", "Snacks", "Zoo"])
        #expect(model.visible.map(\.isChild) == [false, true, true, false])
    }

    @Test func hiddenGoToHiddenSection() throws {
        try Fixtures.seed(
            store,
            [
                Fixtures.category("a", name: "Food"),
                Fixtures.category("b", name: "Games"),
                Fixtures.settings(hiddenCategoryIds: ["b"]),
            ])

        model.reload()

        #expect(model.visible.map(\.name) == ["Food"])
        #expect(model.hidden.map(\.name) == ["Games"])
        #expect(model.hidden.first?.isHidden == true)
    }

    @Test func hiddenParentWithVisibleChildStaysAsContext() throws {
        try Fixtures.seed(
            store,
            [
                Fixtures.category("p", name: "Food"),
                Fixtures.category("c", name: "Dining", parentId: "p"),
                Fixtures.category("h", name: "Games", parentId: "p"),
                Fixtures.settings(hiddenCategoryIds: ["p", "h"]),
            ])

        model.reload()

        #expect(model.visible.map(\.name) == ["Food", "Dining"])
        #expect(model.visible.map(\.isHidden) == [true, false])
        #expect(model.hidden.map(\.name) == ["Food", "Games"])
        #expect(model.hidden.map(\.isChild) == [false, true])
    }

    @Test func orphanChildTreatedAsTopLevel() throws {
        try Fixtures.seed(
            store,
            [
                Fixtures.category("c", name: "Dining", parentId: "missing")
            ])

        model.reload()

        #expect(model.visible.map(\.name) == ["Dining"])
        #expect(model.visible.first?.isChild == false)
    }

    @Test func marksDefaultAndStatus() throws {
        try Fixtures.seed(
            store,
            [Fixtures.category("a", name: "Food", isDefault: true, icon: "\u{1F355}"), Fixtures.category("o", name: "Old")])
        let repository = CategoryRepository(store: store, writer: ChangeWriter(store: store))
        try repository.create(name: "Pets", type: .expense, parentId: nil, icon: "\u{1F35C}")

        model.reload()

        let food = model.visible.first { $0.name == "Food" }
        let pets = model.visible.first { $0.name == "Pets" }
        #expect(food?.isDefault == true)
        #expect(food?.status == nil)
        #expect(pets?.isDefault == false)
        #expect(pets?.status == .pending)
        #expect(food?.icon == "\u{1F355}")
        #expect(pets?.icon == "\u{1F35C}")
        #expect(model.visible.first { $0.name == "Old" }?.icon == EmojiIcon.categoryFallback)
    }

    @Test func switchingTypeReloads() throws {
        try Fixtures.seed(store, [Fixtures.category("b", name: "Salary", type: "income")])
        model.reload()
        #expect(model.visible.isEmpty)

        model.type = .income

        #expect(model.visible.map(\.name) == ["Salary"])
    }

    @Test func dismissErrorClearsMessage() {
        model.dismissError()

        #expect(model.errorMessage == nil)
    }
}
