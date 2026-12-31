import Testing

@testable import GerFin

@MainActor
struct DebtCategoryTests {
    @Test func namesMatchTheDefaults() {
        #expect(DebtKind.lent.categoryName == "Loan")
        #expect(DebtKind.repaid.categoryName == "Debt repayment")
        #expect(DebtKind.borrowed.categoryName == "Debt")
        #expect(DebtKind.collected.categoryName == "Loan collection")
    }

    @Test func picksTheDefaultOverAUserCategoryWithTheSameName() {
        let categories = [
            Fixtures.category("mine", name: "Loan", userId: "user-1"),
            Fixtures.category("default", name: "Loan", isDefault: true),
        ]

        #expect(CategoryDTO.debtCategory(for: .lent, in: categories)?.id == "default")
    }

    @Test func requiresTheMatchingType() {
        let categories = [Fixtures.category("wrong", name: "Loan", type: "income", isDefault: true)]

        #expect(CategoryDTO.debtCategory(for: .lent, in: categories) == nil)
    }

    @Test func returnsNilWhenMissing() {
        #expect(CategoryDTO.debtCategory(for: .borrowed, in: [Fixtures.category("a", name: "Food")]) == nil)
    }

    @Test func classifiesDebtAndSystemCategories() {
        let debt = Fixtures.category("a", name: "Loan collection", type: "income", isDefault: true)
        let transfer = Fixtures.category("b", name: TransactionRepository.outgoingTransferCategory, isDefault: true)
        let own = Fixtures.category("c", name: "Loan", userId: "user-1")

        #expect(debt.isDebtCategory)
        #expect(debt.isSystemCategory)
        #expect(!transfer.isDebtCategory)
        #expect(transfer.isSystemCategory)
        #expect(!own.isDebtCategory)
        #expect(!own.isSystemCategory)
    }
}
