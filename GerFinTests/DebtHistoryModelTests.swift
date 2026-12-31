import Foundation
import Testing

@testable import GerFin

@MainActor
struct DebtHistoryModelTests {
    let store: LocalStore
    let model: DebtHistoryModel

    init() throws {
        store = try Fixtures.store()
        let writer = ChangeWriter(store: store)
        let transactions = TransactionRepository(store: store, writer: writer)
        let repository = DebtRepository(store: store, writer: writer, transactions: transactions)
        try Fixtures.seed(
            store,
            [
                Fixtures.person("p-anna", name: "Anna"),
                Fixtures.person("p-ben", name: "Ben"),
                Fixtures.transaction("tx-1", amount: -50, account: "acc-eur", category: "cat-loan"),
                Fixtures.debtEntry(
                    "d-old", person: "p-anna", kind: .lent, amount: 50, date: "2026-10-01T09:00:00Z",
                    transactionId: "tx-1"),
                Fixtures.debtEntry(
                    "d-new", person: "p-anna", kind: .collected, amount: 20, date: "2026-10-09T09:00:00Z"),
                Fixtures.debtEntry("d-other", person: "p-ben", kind: .borrowed, amount: 10),
            ])
        model = DebtHistoryModel(personId: "p-anna", reader: LocalReader(store: store), repository: repository)
        model.load()
    }

    @Test func listsOnlyThePersonsEntriesNewestFirst() {
        #expect(model.entries.map(\.id) == ["d-new", "d-old"])
        #expect(model.personName == "Anna")
    }

    @Test func labelsEachKind() {
        #expect(model.kindLabel(.lent) == "Lent")
        #expect(model.kindLabel(.borrowed) == "Borrowed")
        #expect(model.kindLabel(.collected) == "Repaid to you")
        #expect(model.kindLabel(.repaid) == "You repaid")
    }

    @Test func fallsBackToTheDefaultDescription() throws {
        let entry = try #require(model.entries.first)
        #expect(model.title(for: entry) == "Repayment from Anna")
    }

    @Test func deleteRemovesTheEntryAndItsTransaction() throws {
        #expect(model.delete("d-old"))

        model.load()
        #expect(model.entries.map(\.id) == ["d-new"])
        #expect(model.errorMessage == nil)
        let reader = LocalReader(store: store)
        #expect(try reader.debtEntries().map(\.id).contains("d-old") == false)
        #expect(try reader.all(TransactionDTO.self).isEmpty)
    }

    @Test func deleteFailureShowsMessage() {
        #expect(model.delete("missing") == false)
        #expect(model.errorMessage == String(localized: "errors.unexpected"))

        model.dismissError()
        #expect(model.errorMessage == nil)
    }
}
