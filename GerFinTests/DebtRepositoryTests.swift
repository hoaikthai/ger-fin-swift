import Foundation
import Testing

@testable import GerFin

@MainActor
struct DebtRepositoryTests {
    let store: LocalStore
    let writer: ChangeWriter
    let repository: DebtRepository
    let date = Fixtures.date("2026-12-20T00:00:00Z")

    init() throws {
        store = try Fixtures.store()
        writer = ChangeWriter(store: store)
        var counter = 0
        let makeId: () -> String = {
            counter += 1
            return "id-\(counter)"
        }
        repository = DebtRepository(
            store: store, writer: writer,
            transactions: TransactionRepository(store: store, writer: writer, makeId: makeId), makeId: makeId)
        try Fixtures.seed(
            store,
            [
                Fixtures.account("acc-eur", currency: "EUR"),
                Fixtures.category("cat-loan", name: "Loan", type: "expense", isDefault: true),
                Fixtures.category("cat-debt", name: "Debt", type: "income", isDefault: true),
                Fixtures.category("cat-collect", name: "Loan collection", type: "income", isDefault: true),
                Fixtures.category("cat-repay", name: "Debt repayment", type: "expense", isDefault: true),
                Fixtures.person("p-anna", name: "Anna"),
            ])
    }

    private func transaction(_ id: String) throws -> TransactionDTO {
        try #require(try store.record(.transaction, id: id)).decoded(TransactionDTO.self)
    }

    private func targets() throws -> [ChangeTarget] {
        try store.changes().map(\.changeTarget)
    }

    @Test func createLoanWithAccountQueuesPersonTransactionEntry() throws {
        let entry = try repository.create(
            kind: .lent, amount: 50, person: .new("Bob"), settlement: .account("acc-eur"), date: date,
            description: "")

        #expect(try targets() == [.person, .transaction, .debtEntry])
        let tx = try transaction(try #require(entry.transactionId))
        #expect(tx.amount == -50)
        #expect(tx.type == .expense)
        #expect(tx.categoryId == "cat-loan")
        #expect(tx.isExcludedFromReports)
        #expect(tx.accountId == "acc-eur")
        #expect(tx.description == "Loan to Bob")
        #expect(entry.currency == "EUR")
        #expect(entry.amount == 50)
        #expect(entry.kind == .lent)
        let body = try #require(try store.changes().last).payloadValue()
        #expect(body["personId"] == .string(entry.personId))
        #expect(body["transactionId"] == .string(tx.id))
        #expect(body["currency"] == .string("EUR"))
        #expect(body["amount"] == .money(50))
        #expect(body["entryDate"] == .date(date))
        #expect(body["kind"] == .string("lent"))
        let personBody = try #require(try store.changes().first).payloadValue()
        #expect(personBody["name"] == .string("Bob"))
    }

    @Test func borrowedTransactionIsPositiveIncome() throws {
        let entry = try repository.create(
            kind: .borrowed, amount: 20, person: .existing("p-anna"), settlement: .account("acc-eur"), date: date,
            description: "Rent help")

        let tx = try transaction(try #require(entry.transactionId))
        #expect(tx.amount == 20)
        #expect(tx.type == .income)
        #expect(tx.categoryId == "cat-debt")
        #expect(tx.description == "Rent help")
        #expect(entry.description == "Rent help")
    }

    @Test func createWithoutTransactionUsesGivenCurrency() throws {
        let entry = try repository.create(
            kind: .lent, amount: 30, person: .existing("p-anna"), settlement: .currency("USD"), date: date,
            description: "")

        #expect(try targets() == [.debtEntry])
        #expect(entry.currency == "USD")
        #expect(entry.transactionId == nil)
        let body = try #require(try store.changes().first).payloadValue()
        #expect(body["transactionId"] == nil)
    }

    @Test func newPersonMatchingExistingNameIsReused() throws {
        let entry = try repository.create(
            kind: .lent, amount: 30, person: .new("anna "), settlement: .currency("EUR"), date: date,
            description: "")

        #expect(entry.personId == "p-anna")
        #expect(try targets() == [.debtEntry])
    }

    @Test func missingCategoryThrowsAndWritesNothing() throws {
        try writer.delete(.category, id: "cat-loan")
        let before = try store.changes().count

        #expect(throws: DebtError.missingDebtCategory) {
            try repository.create(
                kind: .lent, amount: 50, person: .new("Bob"), settlement: .account("acc-eur"), date: date,
                description: "")
        }
        #expect(try store.changes().count == before)
        #expect(try store.records(.person).count == 1)
        #expect(try store.records(.transaction).isEmpty)
        #expect(try store.records(.debtEntry).isEmpty)
    }

    @Test func repaymentCollectsWhenTheyOweMe() throws {
        try Fixtures.seed(store, [Fixtures.debtEntry("d-1", person: "p-anna", kind: .lent, amount: 70)])

        let entry = try repository.recordRepayment(
            personId: "p-anna", currency: "EUR", amount: 30, accountId: "acc-eur", date: date, description: "")

        #expect(entry.kind == .collected)
        let tx = try transaction(try #require(entry.transactionId))
        #expect(tx.amount == 30)
        #expect(tx.categoryId == "cat-collect")
        #expect(tx.description == "Repayment from Anna")
        #expect(try repository.openBalance(personId: "p-anna", currency: "EUR") == 40)
    }

    @Test func repaymentRepaysWhenIOweThem() throws {
        try Fixtures.seed(store, [Fixtures.debtEntry("d-1", person: "p-anna", kind: .borrowed, amount: 70)])

        let entry = try repository.recordRepayment(
            personId: "p-anna", currency: "EUR", amount: 70, accountId: "acc-eur", date: date, description: "")

        #expect(entry.kind == .repaid)
        let tx = try transaction(try #require(entry.transactionId))
        #expect(tx.amount == -70)
        #expect(tx.categoryId == "cat-repay")
        #expect(tx.description == "Repayment to Anna")
        #expect(try repository.openBalance(personId: "p-anna", currency: "EUR") == 0)
    }

    @Test func repaymentAboveBalanceThrows() throws {
        try Fixtures.seed(store, [Fixtures.debtEntry("d-1", person: "p-anna", kind: .lent, amount: 70)])

        #expect(throws: DebtError.exceedsBalance(70)) {
            try repository.recordRepayment(
                personId: "p-anna", currency: "EUR", amount: 80, accountId: "acc-eur", date: date, description: "")
        }
        #expect(try store.changes().isEmpty)
    }

    @Test func repaymentFromAccountInAnotherCurrencyThrows() throws {
        try Fixtures.seed(
            store,
            [
                Fixtures.account("acc-usd", currency: "USD"),
                Fixtures.debtEntry("d-1", person: "p-anna", kind: .lent, amount: 70),
            ])

        #expect(throws: DebtError.currencyMismatch) {
            try repository.recordRepayment(
                personId: "p-anna", currency: "EUR", amount: 30, accountId: "acc-usd", date: date, description: "")
        }
        #expect(try store.changes().isEmpty)
    }

    @Test func repaymentWithNothingOwedThrows() throws {
        #expect(throws: DebtError.nothingOwed) {
            try repository.recordRepayment(
                personId: "p-anna", currency: "EUR", amount: 10, accountId: "acc-eur", date: date, description: "")
        }
    }

    @Test func openBalanceCanExcludeAnEntry() throws {
        try Fixtures.seed(
            store,
            [
                Fixtures.debtEntry("d-1", person: "p-anna", kind: .lent, amount: 70),
                Fixtures.debtEntry("d-2", person: "p-anna", kind: .collected, amount: 20),
            ])

        #expect(try repository.openBalance(personId: "p-anna", currency: "EUR") == 50)
        #expect(try repository.openBalance(personId: "p-anna", currency: "EUR", excluding: "d-2") == 70)
    }

    @Test func deleteQueuesEntryThenTransactionAndWritesOnce() throws {
        try Fixtures.seed(
            store,
            [
                Fixtures.transaction("tx-1", amount: -50, account: "acc-eur", category: "cat-loan"),
                Fixtures.debtEntry("d-1", person: "p-anna", kind: .lent, amount: 50, transactionId: "tx-1"),
            ])
        var writes = 0
        writer.onWrite = { writes += 1 }

        try repository.delete(entryId: "d-1")

        let changes = try store.changes()
        #expect(changes.map(\.changeTarget) == [.debtEntry, .transaction])
        #expect(changes.map(\.changeKind) == [.delete, .delete])
        #expect(changes.map(\.rowId) == ["d-1", "tx-1"])
        #expect(writes == 1)
    }

    @Test func deleteUnknownEntryThrows() {
        #expect(throws: DebtError.notFound) { try repository.delete(entryId: "missing") }
    }

    @Test func defaultDescriptionsNameThePerson() {
        #expect(DebtRepository.defaultDescription(kind: .lent, personName: "Anna") == "Loan to Anna")
        #expect(DebtRepository.defaultDescription(kind: .borrowed, personName: "Anna") == "Debt from Anna")
        #expect(DebtRepository.defaultDescription(kind: .collected, personName: "Anna") == "Repayment from Anna")
        #expect(DebtRepository.defaultDescription(kind: .repaid, personName: "Anna") == "Repayment to Anna")
    }
}
