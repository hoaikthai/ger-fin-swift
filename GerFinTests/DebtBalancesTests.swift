import Foundation
import Testing

@testable import GerFin

@MainActor
struct DebtBalancesTests {
    private let anna = Fixtures.person("p-1", name: "Anna")
    private let ben = Fixtures.person("p-2", name: "Ben")

    @Test func lentAndCollectedNetToWhatIsOwed() {
        let entries = [
            Fixtures.debtEntry("d1", kind: .lent, amount: 50),
            Fixtures.debtEntry("d2", kind: .lent, amount: 40),
            Fixtures.debtEntry("d3", kind: .collected, amount: 20),
        ]

        let balances = DebtBalances.compute(people: [anna], entries: entries)

        #expect(balances == [DebtBalance(person: anna, currency: "EUR", amount: 70)])
    }

    @Test func borrowedOutweighingLentIsNegative() {
        let entries = [
            Fixtures.debtEntry("d1", kind: .lent, amount: 50),
            Fixtures.debtEntry("d2", kind: .borrowed, amount: 80),
        ]

        #expect(DebtBalances.compute(people: [anna], entries: entries).map(\.amount) == [-30])
    }

    @Test func repaidReducesWhatIsOwed() {
        let entries = [
            Fixtures.debtEntry("d1", kind: .borrowed, amount: 100),
            Fixtures.debtEntry("d2", kind: .repaid, amount: 30),
        ]

        #expect(DebtBalances.compute(people: [anna], entries: entries).map(\.amount) == [-70])
    }

    @Test func eachCurrencyOfAPersonGetsItsOwnBalance() {
        let entries = [
            Fixtures.debtEntry("d1", kind: .lent, amount: 50, currency: "EUR"),
            Fixtures.debtEntry("d2", kind: .lent, amount: 1_000_000, currency: "VND"),
        ]

        let balances = DebtBalances.compute(people: [anna], entries: entries)

        #expect(balances.map(\.currency) == ["VND", "EUR"])
        #expect(balances.map(\.amount) == [1_000_000, 50])
        #expect(balances.map(\.id) == ["p-1-VND", "p-1-EUR"])
    }

    @Test func entriesOfMissingPeopleAreSkipped() {
        let entries = [
            Fixtures.debtEntry("d1", person: "gone", kind: .lent, amount: 50),
            Fixtures.debtEntry("d2", person: "p-1", kind: .lent, amount: 10),
        ]

        #expect(DebtBalances.compute(people: [anna], entries: entries).map(\.amount) == [10])
    }

    @Test func entryLinkedToUnknownTransactionStillCounts() {
        let entries = [Fixtures.debtEntry("d1", kind: .lent, amount: 25, transactionId: "not-pulled-yet")]

        #expect(DebtBalances.compute(people: [anna], entries: entries).map(\.amount) == [25])
    }

    @Test func zeroBalancesAreIncluded() {
        let entries = [
            Fixtures.debtEntry("d1", kind: .lent, amount: 50),
            Fixtures.debtEntry("d2", kind: .collected, amount: 50),
        ]

        #expect(DebtBalances.compute(people: [anna], entries: entries).map(\.amount) == [0])
    }

    @Test func sortsByAbsoluteAmountThenName() {
        let entries = [
            Fixtures.debtEntry("d1", person: "p-1", kind: .lent, amount: 20),
            Fixtures.debtEntry("d2", person: "p-2", kind: .borrowed, amount: 20),
            Fixtures.debtEntry("d3", person: "p-3", kind: .lent, amount: 90),
        ]
        let cleo = Fixtures.person("p-3", name: "Cleo")

        let balances = DebtBalances.compute(people: [ben, anna, cleo], entries: entries)

        #expect(balances.map(\.person.name) == ["Cleo", "Anna", "Ben"])
    }

    @Test func openSumsOnePersonInOneCurrency() {
        let entries = [
            Fixtures.debtEntry("d1", person: "p-1", kind: .lent, amount: 50, currency: "EUR"),
            Fixtures.debtEntry("d2", person: "p-1", kind: .collected, amount: 20, currency: "EUR"),
            Fixtures.debtEntry("d3", person: "p-1", kind: .lent, amount: 999, currency: "VND"),
            Fixtures.debtEntry("d4", person: "p-2", kind: .lent, amount: 999, currency: "EUR"),
        ]

        #expect(DebtBalances.open(personId: "p-1", currency: "EUR", entries: entries) == 30)
    }

    @Test func openSkipsTheExcludedEntry() {
        let entries = [
            Fixtures.debtEntry("d1", kind: .lent, amount: 50),
            Fixtures.debtEntry("d2", kind: .collected, amount: 20),
        ]

        #expect(DebtBalances.open(personId: "p-1", currency: "EUR", entries: entries, excluding: "d2") == 50)
    }

    @Test func openIsZeroWithoutEntries() {
        #expect(DebtBalances.open(personId: "p-1", currency: "EUR", entries: []) == 0)
    }
}
