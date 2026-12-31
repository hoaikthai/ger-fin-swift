import Foundation
import Testing

@testable import GerFin

@MainActor
struct ShortcutEntitiesTests {
    private func account(_ id: String, name: String, isActive: Bool = true) -> AccountDTO {
        AccountDTO(id: id, name: name, currency: "VND", balance: 0, isActive: isActive)
    }

    @Test func accountEntitiesListActiveInOrder() {
        let accounts = [
            account("b", name: "Wallet"),
            account("off", name: "Archive", isActive: false),
            account("a", name: "bank 10"),
            account("c", name: "Bank 2"),
        ]

        let entities = AccountEntity.listed(accounts)

        #expect(entities.map(\.id) == ["c", "a", "b"])
        #expect(entities.first?.name == "Bank 2")
        #expect(entities.first?.currency == "VND")
    }

    @Test func categoryEntitiesExcludeHiddenTransferAndDebt() {
        let categories = [
            Fixtures.category("food", name: "Food", type: "expense", icon: "🍜"),
            Fixtures.category("salary", name: "Salary", type: "income"),
            Fixtures.category("hidden", name: "Hidden", type: "expense"),
            Fixtures.category(
                "out", name: TransactionRepository.outgoingTransferCategory, type: "expense", isDefault: true),
            Fixtures.category(
                "in", name: TransactionRepository.incomingTransferCategory, type: "income", isDefault: true),
            Fixtures.category("loan", name: "Loan", type: "expense", isDefault: true),
            Fixtures.category("debt", name: "Debt", type: "income", isDefault: true),
            Fixtures.category("coffee", name: "Coffee", type: "expense"),
        ]

        let entities = CategoryEntity.listed(categories, hiddenIds: ["hidden"])

        #expect(entities.map(\.id) == ["coffee", "food", "salary"])
        #expect(entities.first { $0.id == "food" }?.icon == "🍜")
        #expect(entities.first { $0.id == "coffee" }?.icon == EmojiIcon.categoryFallback)
        #expect(entities.first { $0.id == "salary" }?.type == "income")
    }

    @Test func entitiesForIdsSkipUnknown() {
        let accounts = [account("a", name: "Bank"), account("off", name: "Old", isActive: false)]
        let categories = [Fixtures.category("food"), Fixtures.category("salary", name: "Salary", type: "income")]

        #expect(AccountEntity.entities(for: ["missing", "off", "a"], in: accounts).map(\.id) == ["off", "a"])
        #expect(CategoryEntity.entities(for: ["salary", "gone"], in: categories).map(\.id) == ["salary"])
    }
}
