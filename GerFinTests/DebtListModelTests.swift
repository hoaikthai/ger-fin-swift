import Foundation
import Testing

@testable import GerFin

@MainActor
struct DebtListModelTests {
    let store: LocalStore
    let model: DebtListModel

    init() throws {
        store = try Fixtures.store()
        model = DebtListModel(reader: LocalReader(store: store))
    }

    private func seedMixed() throws {
        try Fixtures.seed(
            store,
            [
                Fixtures.person("p-1", name: "Anna"),
                Fixtures.person("p-2", name: "Ben"),
                Fixtures.person("p-3", name: "Cleo"),
                Fixtures.debtEntry("d-1", person: "p-1", kind: .lent, amount: 50),
                Fixtures.debtEntry("d-2", person: "p-2", kind: .borrowed, amount: 20),
                Fixtures.debtEntry("d-3", person: "p-3", kind: .lent, amount: 30),
                Fixtures.debtEntry("d-4", person: "p-3", kind: .collected, amount: 30),
            ])
    }

    @Test func splitsBalancesBySign() throws {
        try seedMixed()

        model.load()

        #expect(model.owedToYou.map(\.person.id) == ["p-1"])
        #expect(model.youOwe.map(\.person.id) == ["p-2"])
        #expect(model.settled.map(\.person.id) == ["p-3"])
    }

    @Test func settledStartsHiddenAndToggles() throws {
        try seedMixed()
        model.load()

        #expect(model.showsSettled == false)
        #expect(model.visibleSettled.isEmpty)

        model.showsSettled = true

        #expect(model.visibleSettled.map(\.person.id) == ["p-3"])
    }

    @Test func isEmptyWithoutEntries() throws {
        model.load()
        #expect(model.isEmpty)

        try seedMixed()
        model.load()
        #expect(model.isEmpty == false)
    }

    @Test func separatesCurrenciesOfOnePerson() throws {
        try Fixtures.seed(
            store,
            [
                Fixtures.person("p-1"),
                Fixtures.debtEntry("d-1", person: "p-1", kind: .lent, amount: 10, currency: "EUR"),
                Fixtures.debtEntry("d-2", person: "p-1", kind: .borrowed, amount: 5, currency: "VND"),
            ])

        model.load()

        #expect(model.owedToYou.map(\.currency) == ["EUR"])
        #expect(model.youOwe.map(\.currency) == ["VND"])
    }
}
