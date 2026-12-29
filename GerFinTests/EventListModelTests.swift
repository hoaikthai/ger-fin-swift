import Foundation
import Testing

@testable import GerFin

@MainActor
struct EventListModelTests {
    static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }()

    let store: LocalStore

    init() throws {
        store = try Fixtures.store()
    }

    private func model(_ rows: [any SyncDTO]) throws -> EventListModel {
        try Fixtures.seed(store, rows)
        let model = EventListModel(reader: LocalReader(store: store), calendar: Self.calendar)
        model.load()
        return model
    }

    @Test func ordersByStartDateNewestFirstThenUndatedByName() throws {
        let model = try model([
            Fixtures.event("u2", name: "Zed"),
            Fixtures.event("old", name: "Old", start: "2026-01-01T12:00:00Z", end: "2026-01-02T12:00:00Z"),
            Fixtures.event("u1", name: "Alpha"),
            Fixtures.event("new", name: "New", start: "2026-12-01T12:00:00Z", end: "2026-12-02T12:00:00Z"),
        ])
        #expect(model.active.map(\.id) == ["new", "old", "u1", "u2"])
    }

    @Test func splitsActiveAndArchived() throws {
        let model = try model([
            Fixtures.event("a", name: "A"),
            Fixtures.event("b", name: "B", isArchived: true),
        ])
        #expect(model.active.map(\.id) == ["a"])
        #expect(model.archived.map(\.id) == ["b"])
        #expect(!model.isEmpty)
    }

    @Test func rowCarriesRangeCountAndSpent() throws {
        let model = try model([
            Fixtures.settings(baseCurrency: "VND"),
            Fixtures.account("acc-1", currency: "VND"),
            Fixtures.event("e", name: "Trip", start: "2026-12-01T12:00:00Z", end: "2026-12-03T12:00:00Z"),
            Fixtures.transaction("t1", amount: -100, eventId: "e"),
            Fixtures.transaction("t2", amount: -50, eventId: "e"),
            Fixtures.transaction("t3", amount: 30, eventId: "e"),
            Fixtures.transaction("t4", amount: -999),
        ])
        let row = try #require(model.active.first)
        #expect(row.transactionCount == 3)
        #expect(row.spent == 150)
        #expect(row.currency == "VND")
        #expect(row.dateRange == Fixtures.date("2026-12-01T00:00:00Z")...Fixtures.date("2026-12-03T00:00:00Z"))
    }

    @Test func undatedEventHasNoRange() throws {
        let model = try model([Fixtures.event("e", name: "Trip")])
        #expect(model.active.first?.dateRange == nil)
        #expect(model.active.first?.transactionCount == 0)
    }

    @Test func rowCarriesIconWithFallback() throws {
        let model = try model([
            Fixtures.event("a", name: "A", icon: "\u{1F3D4}\u{FE0F}"),
            Fixtures.event("b", name: "B"),
        ])
        #expect(model.active.map(\.icon) == ["\u{1F3D4}\u{FE0F}", EmojiIcon.eventFallback])
    }

    @Test func emptyStoreIsEmpty() throws {
        #expect(try model([]).isEmpty)
    }
}
