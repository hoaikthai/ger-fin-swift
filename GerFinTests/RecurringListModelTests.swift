import Foundation
import Testing
@testable import GerFin

@MainActor
struct RecurringListModelTests {
    let store: LocalStore
    let now = Fixtures.date("2026-12-23T09:00:00Z")

    init() throws {
        store = try Fixtures.store()
    }

    private func template(_ id: String, name: String = "Rent", type: TransactionType = .expense, amount: Decimal = 500,
                          account: String = "acc-1", frequency: String = "monthly", next: String? = "2026-12-25T12:00:00Z",
                          end: String? = nil, active: Bool = true) -> RecurringTransactionDTO {
        RecurringTransactionDTO(id: id, type: type, amount: amount, description: name, categoryId: "cat-1",
                                accountId: account, frequency: frequency,
                                startDate: Fixtures.date("2026-10-25T12:00:00Z"),
                                endDate: end.map(Fixtures.date), nextDueDate: next.map(Fixtures.date), isActive: active)
    }

    private func model(_ rows: [any SyncDTO] = []) throws -> RecurringListModel {
        try Fixtures.seed(store, rows + [Fixtures.account("acc-1", currency: "USD"), Fixtures.account("acc-2", currency: "VND")])
        let model = RecurringListModel(reader: LocalReader(store: store), now: { now })
        model.load()
        return model
    }

    private func rows(_ model: RecurringListModel, _ kind: RecurringSectionKind) -> [RecurringRowItem] {
        model.sections.first { $0.kind == kind }?.rows ?? []
    }

    @Test func emptyStoreIsEmpty() throws {
        let model = try model()

        #expect(model.isEmpty)
        #expect(model.sections.isEmpty)
        #expect(model.errorMessage == nil)
    }

    @Test func activeSortedByNextDateThenDescription() throws {
        let model = try model([
            template("a", name: "Zeta", next: "2026-12-24T12:00:00Z"),
            template("b", name: "Beta", next: "2026-12-30T12:00:00Z"),
            template("c", name: "Alpha", next: "2026-12-30T12:00:00Z"),
        ])

        #expect(rows(model, .active).map(\.id) == ["a", "c", "b"])
        #expect(rows(model, .active).first?.status == .next(Fixtures.date("2026-12-24T12:00:00Z")))
    }

    @Test func activeWithoutNextDueUsesStartDate() throws {
        let model = try model([template("a", next: nil)])

        #expect(rows(model, .active).first?.status == .next(Fixtures.date("2026-10-25T12:00:00Z")))
    }

    @Test func inactiveSortedByDescriptionWithStatus() throws {
        let model = try model([
            template("p", name: "Paused", active: false),
            template("w", name: "Within", next: "2026-12-25T12:00:00Z", end: "2026-12-25T00:00:00Z", active: false),
            template("e", name: "Ended", next: "2026-12-26T12:00:00Z", end: "2026-12-25T12:00:00Z", active: false),
        ])

        let ended = rows(model, .ended)
        #expect(ended.map(\.id) == ["e", "p", "w"])
        #expect(ended[0].status == .ended(Fixtures.date("2026-12-25T12:00:00Z")))
        #expect(ended[1].status == .paused)
        #expect(ended[2].status == .paused)
        #expect(rows(model, .active).isEmpty)
        #expect(model.sections.map(\.kind) == [.ended])
    }

    @Test func amountIsSignedByTypeInAccountCurrency() throws {
        let model = try model([
            template("x", name: "Rent", type: .expense, amount: 500),
            template("i", name: "Salary", type: .income, amount: 2_000, account: "acc-2"),
        ])

        let byId = Dictionary(uniqueKeysWithValues: rows(model, .active).map { ($0.id, $0) })
        #expect(byId["x"]?.amount == -500)
        #expect(byId["x"]?.currency == "USD")
        #expect(byId["i"]?.amount == 2_000)
        #expect(byId["i"]?.currency == "VND")
    }

    @Test func frequencyParsedOrNil() throws {
        let model = try model([template("a", name: "A", frequency: "weekly"), template("b", name: "B", frequency: "odd")])

        #expect(rows(model, .active).map(\.frequency) == [.weekly, nil])
    }

    @Test func pendingChangeShowsSyncStatus() throws {
        let model = try model([template("a")])
        let writer = ChangeWriter(store: store)
        var row = template("a")
        row.isActive = false
        try writer.update(row, changes: .object(["isActive": .bool(false)]), mergesIntoCreate: false)
        model.load()

        #expect(rows(model, .ended).first?.syncStatus == .pending)
    }
}
