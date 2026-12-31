import Foundation
import Testing

@testable import GerFin

@MainActor
struct DebtFormModelTests {
    let store: LocalStore
    let model: DebtFormModel

    init() throws {
        store = try Fixtures.store()
        let writer = ChangeWriter(store: store)
        let transactions = TransactionRepository(store: store, writer: writer)
        let repository = DebtRepository(store: store, writer: writer, transactions: transactions)
        try Fixtures.seed(
            store,
            [
                Fixtures.settings(baseCurrency: "EUR"),
                Fixtures.account("acc-eur", currency: "EUR"),
                Fixtures.account("acc-old", currency: "EUR", isActive: false),
                Fixtures.category("cat-loan", name: "Loan", type: "expense", isDefault: true),
                Fixtures.category("cat-debt", name: "Debt", type: "income", isDefault: true),
                Fixtures.person("p-anna", name: "Anna"),
                Fixtures.person("p-ben", name: "Ben"),
            ])
        model = DebtFormModel(reader: LocalReader(store: store), repository: repository)
    }

    private func entries() throws -> [DebtEntryDTO] {
        try LocalReader(store: store).debtEntries()
    }

    @Test func startsWithDefaults() {
        #expect(model.kind == .lent)
        #expect(model.createsTransaction)
        #expect(model.accountId == "acc-eur")
        #expect(model.accounts.map(\.id) == ["acc-eur"])
        #expect(model.currency == "EUR")
        #expect(!model.canSave)
    }

    @Test func savesLoanWithAccount() throws {
        model.amountText = "40"
        model.personQuery = "Cleo"

        #expect(model.canSave)
        #expect(model.save())

        let entry = try #require(try entries().first)
        #expect(entry.kind == .lent)
        #expect(entry.amount == 40)
        #expect(entry.currency == "EUR")
        #expect(entry.transactionId != nil)
        #expect(try LocalReader(store: store).people().contains { $0.name == "Cleo" })
    }

    @Test func savesDebtWithCurrencyOnly() throws {
        model.kind = .borrowed
        model.createsTransaction = false
        model.currency = "USD"
        model.amountText = "15"
        model.personQuery = "Ben"

        #expect(model.save())

        let entry = try #require(try entries().first)
        #expect(entry.kind == .borrowed)
        #expect(entry.currency == "USD")
        #expect(entry.transactionId == nil)
    }

    @Test func typedNameSuggestsAndSavesExistingPerson() throws {
        model.personQuery = "anna"

        #expect(model.personMatches.map(\.id) == ["p-anna"])

        model.select(try #require(model.personMatches.first))
        model.amountText = "10"

        #expect(model.selectedPersonId == "p-anna")
        #expect(model.personMatches.isEmpty)
        #expect(model.save())
        #expect(try entries().map(\.personId) == ["p-anna"])
        #expect(try LocalReader(store: store).people().count == 2)
    }

    @Test func editingNameAfterSelectingClearsSelection() throws {
        model.select(try #require(try LocalReader(store: store).people().first { $0.id == "p-anna" }))
        model.personQuery = "Annabel"

        #expect(model.selectedPersonId == nil)
    }

    @Test func saveIsDisabledWithoutAmountOrPerson() {
        model.personQuery = "Ben"
        #expect(!model.canSave)
        #expect(!model.save())

        model.personQuery = "  "
        model.amountText = "5"
        #expect(!model.canSave)
        #expect(model.personError != nil)
    }

    @Test func personNameIsLimitedTo100Characters() {
        model.amountText = "5"
        model.personQuery = " " + String(repeating: "é", count: 100) + " "
        #expect(model.canSave)
        #expect(model.personError == nil)

        model.personQuery = String(repeating: "é", count: 101)
        #expect(!model.canSave)
        #expect(!model.save())
        #expect(model.personError == String(localized: "debts.validation.personLength"))
    }

    @Test func disablingTransactionUsesPickedCurrencyForAmountRules() {
        model.createsTransaction = false
        model.currency = "VND"
        model.amountText = "12.5"

        #expect(model.amountText == "12")
    }

    @Test func numberPadKeysEditTheAmount() {
        for key in [NumberPadKey.digit(1), .digit(2), .decimal, .digit(5)] { model.apply(key) }
        #expect(model.amountText == "12.5")
        model.apply(.delete)
        #expect(model.amountText == "12.")
    }

    @Test func numberPadFollowsWholeOnlyCurrency() {
        model.createsTransaction = false
        model.currency = "VND"
        for key in [NumberPadKey.digit(5), .decimal, .thousand] { model.apply(key) }

        #expect(model.amountText == "5000")
        #expect(model.isWholeOnly)
    }
}
