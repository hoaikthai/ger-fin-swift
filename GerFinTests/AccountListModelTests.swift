import Foundation
import Testing

@testable import GerFin

@MainActor
struct AccountListModelTests {
    let store: LocalStore
    let model: AccountListModel
    let repository: AccountRepository

    init() throws {
        store = try Fixtures.store()
        let writer = ChangeWriter(store: store)
        repository = AccountRepository(store: store, writer: writer)
        model = AccountListModel(reader: LocalReader(store: store))
    }

    @Test func splitsAndSortsByName() throws {
        try Fixtures.seed(
            store,
            [
                AccountDTO(id: "1", name: "b Savings", currency: "VND", balance: 10),
                AccountDTO(id: "2", name: "A Main", currency: "VND", balance: 20),
                AccountDTO(id: "3", name: "Old", currency: "VND", balance: 0, isActive: false),
            ])

        model.reload()

        #expect(model.active.map(\.name) == ["A Main", "b Savings"])
        #expect(model.archived.map(\.name) == ["Old"])
        #expect(model.isEmpty == false)
        #expect(model.errorMessage == nil)
    }

    @Test func rowsCarryTheAccountIconOrFallback() throws {
        try Fixtures.seed(
            store,
            [
                AccountDTO(id: "1", name: "A", currency: "VND", balance: 0, icon: "\u{1F437}"),
                AccountDTO(id: "2", name: "B", currency: "VND", balance: 0),
            ])

        model.reload()

        #expect(model.active.map(\.icon) == ["\u{1F437}", "\u{1F3E6}"])
    }

    @Test func balancesIncludePendingEffects() throws {
        try Fixtures.seed(
            store,
            [
                AccountDTO(id: "main", name: "A Main", currency: "VND", balance: 1_000_000),
                Fixtures.category(),
            ])
        let transactions = TransactionRepository(store: store, writer: ChangeWriter(store: store))
        try transactions.create(
            type: .expense, amount: -50_000, description: "Lunch", categoryId: "cat-1",
            accountId: "main", date: Date())

        model.reload()

        #expect(model.active.first?.balance == 950_000)
    }

    @Test func statusComesFromQueuedChanges() throws {
        let row = try repository.create(
            name: "Wallet", currency: "USD", initialBalance: 5, description: nil, icon: EmojiIcon.accountFallback)

        model.reload()

        #expect(model.active.first { $0.id == row.id }?.status == .pending)
    }

    @Test func emptyStore() {
        model.reload()

        #expect(model.isEmpty)
    }

    @Test func reloadPicksUpNewAccount() throws {
        model.reload()
        #expect(model.active.isEmpty)

        try repository.create(name: "Wallet", currency: "USD", initialBalance: 5, description: nil, icon: EmojiIcon.accountFallback)
        model.reload()

        #expect(model.active.map(\.name) == ["Wallet"])
    }
}
