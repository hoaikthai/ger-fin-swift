import Foundation
import Testing

@testable import GerFin

@MainActor
struct RepaymentModelTests {
    let store: LocalStore
    let reader: LocalReader
    let repository: DebtRepository

    init() throws {
        store = try Fixtures.store()
        reader = LocalReader(store: store)
        let writer = ChangeWriter(store: store)
        repository = DebtRepository(
            store: store, writer: writer, transactions: TransactionRepository(store: store, writer: writer))
        try Fixtures.seed(
            store,
            [
                Fixtures.account("acc-eur", currency: "EUR"),
                Fixtures.account("acc-eur-old", currency: "EUR", isActive: false),
                Fixtures.account("acc-usd", currency: "USD"),
                Fixtures.category("cat-collect", name: "Loan collection", type: "income", isDefault: true),
                Fixtures.category("cat-repay", name: "Debt repayment", type: "expense", isDefault: true),
                Fixtures.person("p-anna", name: "Anna"),
                Fixtures.debtEntry("d-1", person: "p-anna", kind: .lent, amount: 50, currency: "EUR"),
                Fixtures.debtEntry("d-2", person: "p-anna", kind: .lent, amount: 20, currency: "USD"),
            ])
    }

    private func model(_ currency: String, amount: Decimal) throws -> RepaymentModel {
        let person = try #require(try reader.people().first)
        return RepaymentModel(
            balance: DebtBalance(person: person, currency: currency, amount: amount), reader: reader,
            repository: repository)
    }

    @Test func prefillsFullBalanceAndTitle() throws {
        let model = try model("EUR", amount: 50)

        #expect(model.amountText == "50")
        #expect(model.title == "Anna repaid you")
        #expect(model.canSave)
    }

    @Test func showsOpenBalanceAsMagnitude() throws {
        let owed = Formatters.currency(50, code: "EUR")

        #expect(try model("EUR", amount: -50).openBalanceText == "Still owed: \(owed)")
    }

    @Test func titleForDebtYouOwe() throws {
        #expect(try model("EUR", amount: -50).title == "You repaid Anna")
    }

    @Test func listsOnlyActiveAccountsInTappedCurrency() throws {
        #expect(try model("EUR", amount: 50).accounts.map(\.id) == ["acc-eur"])
        #expect(try model("USD", amount: 20).accounts.map(\.id) == ["acc-usd"])
    }

    @Test func numberPadKeysEditThePrefilledAmount() throws {
        let model = try model("EUR", amount: 50)
        model.apply(.delete)
        model.apply(.delete)
        for key in [NumberPadKey.digit(3), .decimal, .digit(5)] { model.apply(key) }

        #expect(model.amountText == "3.5")
        #expect(!model.isWholeOnly)
        #expect(model.canSave)
    }

    @Test func amountAboveBalanceDisablesSave() throws {
        let model = try model("EUR", amount: 50)
        model.amountText = "50.01"

        #expect(!model.canSave)
        #expect(!model.save())
    }

    @Test func partialRepaymentSaves() throws {
        let model = try model("EUR", amount: 50)
        model.amountText = "20"

        #expect(model.save())

        let collected = try reader.debtEntries().filter { $0.kind == .collected }
        #expect(collected.map(\.amount) == [20])
        #expect(collected.map(\.currency) == ["EUR"])
    }

    @Test func noAccountInCurrencyBlocksSave() throws {
        let model = try model("GBP", amount: 10)

        #expect(!model.hasAccount)
        #expect(!model.canSave)
        #expect(!model.save())
        #expect(model.noAccountMessage == "Add an account in GBP to record this repayment.")
    }
}
