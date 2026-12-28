import Foundation
import Testing

@testable import GerFin

@MainActor
struct EventPickerOptionsTests {
    static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }()

    private func ids(_ events: [EventDTO], on iso: String = "2026-12-05T10:00:00Z") -> [String] {
        EventPickerOptions.make(events: events, date: Fixtures.date(iso), calendar: Self.calendar).map(\.id)
    }

    @Test func containingEventsComeFirstThenOthersByName() {
        let events = [
            Fixtures.event("zoo", name: "Zoo"),
            Fixtures.event("ski", name: "Ski", start: "2026-12-01T12:00:00Z", end: "2026-12-10T12:00:00Z"),
            Fixtures.event("old", name: "Alpha", start: "2026-01-01T12:00:00Z", end: "2026-01-03T12:00:00Z"),
            Fixtures.event("bali", name: "Bali", start: "2026-12-05T12:00:00Z", end: "2026-12-05T12:00:00Z"),
        ]
        #expect(ids(events) == ["bali", "ski", "old", "zoo"])
    }

    @Test func archivedEventsAreLeftOut() {
        let events = [
            Fixtures.event("a", name: "A", isArchived: true),
            Fixtures.event("b", name: "B"),
        ]
        #expect(ids(events) == ["b"])
    }

    @Test func rangeEndsAreInclusive() {
        let events = [
            Fixtures.event("undated", name: "A"),
            Fixtures.event("ranged", name: "B", start: "2026-12-01T12:00:00Z", end: "2026-12-05T12:00:00Z"),
        ]
        #expect(ids(events, on: "2026-12-05T23:00:00Z") == ["ranged", "undated"])
        #expect(ids(events, on: "2026-12-06T00:30:00Z") == ["undated", "ranged"])
    }

    @Test func selectedArchivedEventStaysAvailable() {
        let events = [Fixtures.event("a", name: "A", isArchived: true), Fixtures.event("b", name: "B")]
        let options = EventPickerOptions.make(
            events: events, date: Fixtures.date("2026-12-05T10:00:00Z"), selectedId: "a", calendar: Self.calendar)
        #expect(options.map(\.id) == ["b", "a"])
    }
}
