import Foundation
import Testing

@testable import GerFin

@MainActor
struct EventDetailModelTests {
    static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }()

    let store: LocalStore

    init() throws {
        store = try Fixtures.store()
    }

    private func model(_ rows: [any SyncDTO]) throws -> EventDetailModel {
        try Fixtures.seed(store, rows)
        let model = EventDetailModel(eventId: "e", reader: LocalReader(store: store), calendar: Self.calendar)
        model.load()
        return model
    }

    private static let base: [any SyncDTO] = [
        Fixtures.settings(baseCurrency: "VND"),
        Fixtures.account("acc-1", currency: "VND"),
        Fixtures.category("cat-1", name: "Food"),
        Fixtures.event("e", name: "Trip"),
    ]

    @Test func totalsFollowEventFigures() throws {
        let model = try model(
            Self.base + [
                Fixtures.transaction("t1", amount: -100, eventId: "e"),
                Fixtures.transaction("t2", amount: 40, eventId: "e"),
                Fixtures.transaction("t3", amount: -7, eventId: "other"),
            ])
        let figures = try #require(model.figures)
        #expect(figures.spent == 100)
        #expect(figures.income == 40)
        #expect(figures.net == -60)
        #expect(figures.transactionCount == 2)
        #expect(model.currency == "VND")
        #expect(model.event?.name == "Trip")
    }

    @Test func groupsTransactionsByDayNewestFirst() throws {
        let model = try model(
            Self.base + [
                Fixtures.transaction("t1", date: "2026-12-01T09:00:00Z", eventId: "e"),
                Fixtures.transaction("t2", date: "2026-12-03T09:00:00Z", eventId: "e"),
                Fixtures.transaction("t3", date: "2026-12-03T18:00:00Z", eventId: "e"),
            ])
        #expect(model.days.map(\.id) == [Fixtures.date("2026-12-03T00:00:00Z"), Fixtures.date("2026-12-01T00:00:00Z")])
        #expect(model.days.first?.items.count == 2)
    }

    @Test func missingEventLoadsNil() throws {
        let model = try model([Fixtures.settings()])
        #expect(model.event == nil)
        #expect(model.days.isEmpty)
    }
}
