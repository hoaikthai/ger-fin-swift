import Foundation
import Testing

@testable import GerFin

@MainActor
struct BudgetRepositoryTests {
    let store: LocalStore
    let repository: BudgetRepository
    let now = Fixtures.date("2026-12-22T10:00:00Z")

    init() throws {
        store = try Fixtures.store()
        var counter = 0
        repository = BudgetRepository(
            store: store, writer: ChangeWriter(store: store),
            makeId: {
                counter += 1
                return "ID-\(counter)"
            })
    }

    private func stored(_ id: String) throws -> BudgetDTO {
        try #require(try store.record(.budget, id: id)).decoded(BudgetDTO.self)
    }

    private func payloadKeys(_ payload: JSONValue) -> Set<String> {
        guard case .object(let object) = payload else { return [] }
        return Set(object.keys)
    }

    private func monthly(categoryId: String? = "cat") -> NewBudget {
        NewBudget(
            categoryId: categoryId, periodType: .monthly, amount: 500, rollover: true, isRepeating: true,
            periodEnd: nil)
    }

    @Test func createMonthlyWritesRowAndBody() throws {
        let row = try repository.create(monthly(), currency: "VND", now: now)

        let saved = try stored(row.id)
        #expect(saved.periodStart == BudgetPeriod.utcDate(year: 2026, month: 12, day: 1))
        #expect(saved.periodEnd == BudgetPeriod.utcDate(year: 2026, month: 12, day: 31))
        #expect(saved.currency == "VND")
        #expect(saved.seriesId == saved.seriesId.lowercased())
        #expect(saved.seriesId != saved.id)
        #expect(saved.rollover && saved.isRepeating && saved.isActive)
        let change = try #require(try store.changes().first)
        #expect(change.changeKind == .create)
        let body = try change.payloadValue()
        #expect(
            payloadKeys(body) == [
                "id", "amount", "categoryId", "isRepeating", "periodType", "rollover",
                "clientModifiedAt",
            ])
        #expect(body["periodType"] == .string("monthly"))
        #expect(body["categoryId"] == .string("cat"))
    }

    @Test func createOverallOmitsCategoryId() throws {
        try repository.create(monthly(categoryId: nil), currency: "VND", now: now)

        let body = try #require(try store.changes().first).payloadValue()
        #expect(!payloadKeys(body).contains("categoryId"))
    }

    @Test func createCustomSendsPeriodEnd() throws {
        let new = NewBudget(
            categoryId: nil, periodType: .custom, amount: 300, rollover: true, isRepeating: true,
            periodEnd: BudgetPeriod.utcDate(year: 2027, month: 1, day: 10))

        let row = try repository.create(new, currency: "VND", now: now)

        let body = try #require(try store.changes().first).payloadValue()
        #expect(payloadKeys(body) == ["id", "amount", "periodEnd", "periodType", "clientModifiedAt"])
        #expect(body["periodEnd"] == .string("2027-01-10"))
        let saved = try stored(row.id)
        #expect(saved.isRepeating == false)
        #expect(saved.rollover == false)
    }

    @Test func updateSendsOnlyChangedFields() throws {
        try Fixtures.seed(store, [Fixtures.budget("b", amount: 100)])

        try repository.update("b", amount: 250, rollover: false, isRepeating: nil)

        #expect(try stored("b").amount == 250)
        let body = try #require(try store.changes().first).payloadValue()
        #expect(payloadKeys(body) == ["amount", "clientModifiedAt"])
    }

    @Test func updateMissingThrows() {
        #expect(throws: BudgetRepository.RepositoryError.notFound) {
            try repository.update("nope", amount: 1, rollover: nil, isRepeating: nil)
        }
    }

    @Test func deleteSeriesDeletesAllRows() throws {
        try Fixtures.seed(
            store,
            [
                Fixtures.budget("a", seriesId: "s1"),
                Fixtures.budget("b", start: "2026-11-01T00:00:00Z", end: "2026-11-30T00:00:00Z", seriesId: "s1"),
                Fixtures.budget("c", seriesId: "s2"),
            ])

        try repository.delete(seriesId: "s1")

        #expect(try store.record(.budget, id: "a")?.deletedLocally == true)
        #expect(try store.record(.budget, id: "b")?.deletedLocally == true)
        #expect(try store.record(.budget, id: "c")?.deletedLocally == false)
        let changes = try store.changes()
        #expect(changes.count == 2)
        #expect(changes.allSatisfy { $0.changeKind == .delete })
    }

    @Test func deleteUnsentCreateQueuesNothing() throws {
        let row = try repository.create(monthly(), currency: "VND", now: now)

        try repository.delete(seriesId: row.seriesId)

        #expect(try store.changes().isEmpty)
        #expect(try store.records(.budget, includeDeleted: true).isEmpty)
    }
}
