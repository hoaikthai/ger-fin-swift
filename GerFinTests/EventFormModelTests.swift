import Foundation
import Testing

@testable import GerFin

@MainActor
struct EventFormModelTests {
    static let now = Fixtures.date("2026-12-10T10:00:00Z")

    static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }()

    let store: LocalStore
    let repository: EventRepository

    init() throws {
        store = try Fixtures.store()
        let writer = ChangeWriter(store: store)
        repository = EventRepository(
            store: store, writer: writer, transactions: TransactionRepository(store: store, writer: writer),
            makeId: { "ev-new" })
    }

    private func model(_ rows: [any SyncDTO] = [], editing: String? = nil) throws -> EventFormModel {
        try Fixtures.seed(store, rows)
        let reader = LocalReader(store: store)
        let event = try editing.flatMap { id in try reader.events().first { $0.id == id } }
        return EventFormModel(
            reader: reader, repository: repository, editing: event, now: { Self.now }, calendar: Self.calendar)
    }

    private func payload() throws -> [String: JSONValue] {
        guard case .object(let body) = try #require(try store.changes().last).payloadValue() else { return [:] }
        return body
    }

    @Test func emptyOrBlankNameCannotSave() throws {
        let model = try model()
        #expect(!model.canSave)
        model.name = "   "
        #expect(!model.canSave)
        #expect(!model.save())
        #expect(try store.changes().isEmpty)
    }

    @Test func nameOf100CharactersSavesAnd101DoesNot() throws {
        let model = try model()
        model.name = String(repeating: "a", count: 100)
        #expect(model.nameError == nil)
        #expect(model.canSave)
        model.name = String(repeating: "a", count: 101)
        #expect(model.nameError != nil)
        #expect(!model.canSave)
        #expect(!model.save())
    }

    @Test func nameLengthCountsUnicodeScalarsLikeTheAPI() throws {
        let model = try model()
        let family = "👨‍👩‍👧"
        #expect(family.unicodeScalars.count == 5)
        model.name = String(repeating: family, count: 20)
        #expect(model.nameError == nil)
        model.name = String(repeating: family, count: 21)
        #expect(model.nameError == String(localized: "validation.event.nameTooLong"))
        #expect(!model.canSave)
    }

    @Test func newEventNameTakenIgnoringCaseCannotSave() throws {
        let model = try model([Fixtures.event("e1", name: "Thai Trip")])
        model.name = "  thai TRIP "
        #expect(model.nameError == String(localized: "validation.event.nameTaken"))
        #expect(!model.canSave)
        #expect(!model.save())
        #expect(try store.changes().isEmpty)
        model.name = "Japan"
        #expect(model.nameError == nil)
        #expect(model.canSave)
    }

    @Test func editedEventNameTakenByAnotherEventCannotSave() throws {
        let model = try model([Fixtures.event("e1", name: "Thai Trip"), Fixtures.event("e2", name: "Japan")], editing: "e2")
        model.name = "THAI TRIP"
        #expect(model.nameError == String(localized: "validation.event.nameTaken"))
        #expect(!model.canSave)
    }

    @Test func editedEventMayKeepOrRecaseItsOwnName() throws {
        let model = try model([Fixtures.event("e1", name: "Thai Trip")], editing: "e1")
        #expect(model.nameError == nil)
        model.name = "thai trip"
        #expect(model.nameError == nil)
        #expect(model.canSave)
    }

    @Test func endBeforeStartIsRejectedOnlyWithDates() throws {
        let model = try model()
        model.name = "Trip"
        model.startDate = Fixtures.date("2026-12-10T00:00:00Z")
        model.endDate = Fixtures.date("2026-12-09T00:00:00Z")
        #expect(model.dateError == nil)
        model.hasDates = true
        #expect(model.dateError != nil)
        #expect(!model.canSave)
        model.endDate = Fixtures.date("2026-12-10T08:00:00Z")
        #expect(model.dateError == nil)
        #expect(model.canSave)
    }

    @Test func createSendsTrimmedNameAndDates() throws {
        let model = try model()
        model.name = "  Trip  "
        model.hasDates = true
        model.startDate = Fixtures.date("2026-12-10T00:00:00Z")
        model.endDate = Fixtures.date("2026-12-12T00:00:00Z")
        #expect(model.save())
        let body = try payload()
        #expect(body["name"] == .string("Trip"))
        #expect(body["startDate"] == .date(Fixtures.date("2026-12-10T12:00:00Z")))
        #expect(body["endDate"] == .date(Fixtures.date("2026-12-12T12:00:00Z")))
    }

    @Test func newEventPreselectsTheFallbackIconAndSavesIt() throws {
        let model = try model()
        #expect(model.icon == "\u{1F5D3}\u{FE0F}")
        model.name = "Trip"
        #expect(model.save())
        #expect(try payload()["icon"] == .string("\u{1F5D3}\u{FE0F}"))
    }

    @Test func pickedIconIsSavedOnCreate() throws {
        let model = try model()
        model.name = "Trip"
        model.pickIcon("\u{1F3D6}\u{FE0F}")
        #expect(model.icon == "\u{1F3D6}\u{FE0F}")
        #expect(model.save())
        #expect(try payload()["icon"] == .string("\u{1F3D6}\u{FE0F}"))
    }

    @Test func invalidPickedIconIsIgnored() throws {
        let model = try model()
        model.pickIcon("abc")
        #expect(model.icon == "\u{1F5D3}\u{FE0F}")
    }

    @Test func editLoadsTheEventIconOrFallback() throws {
        let withIcon = try model([Fixtures.event("e", icon: "\u{1F3D6}\u{FE0F}")], editing: "e")
        #expect(withIcon.icon == "\u{1F3D6}\u{FE0F}")
        let other = try model([Fixtures.event("n")], editing: "n")
        #expect(other.icon == "\u{1F5D3}\u{FE0F}")
    }

    @Test func pickingADifferentIconMakesEditSavableAndSendsIt() throws {
        let model = try model([Fixtures.event("e", icon: "\u{1F3D6}\u{FE0F}")], editing: "e")
        #expect(!model.canSave)
        model.pickIcon("\u{1F3D6}\u{FE0F}")
        #expect(!model.canSave)
        model.pickIcon("\u{1F3D5}\u{FE0F}")
        #expect(model.canSave)
        #expect(model.save())
        let body = try payload()
        #expect(body["icon"] == .string("\u{1F3D5}\u{FE0F}"))
        #expect(body["name"] == nil)
    }

    @Test func createWithoutDatesOmitsThem() throws {
        let model = try model()
        model.name = "Trip"
        #expect(model.save())
        let body = try payload()
        #expect(body["startDate"] == nil)
        #expect(body["endDate"] == nil)
    }

    @Test func editLoadsValuesAndUnlinkCount() throws {
        let model = try model(
            [
                Fixtures.event("e", name: "Trip", start: "2026-12-01T12:00:00Z", end: "2026-12-03T12:00:00Z", isArchived: true),
                Fixtures.transaction("t1", eventId: "e"),
                Fixtures.transaction("t2", eventId: "e"),
                Fixtures.transaction("t3"),
            ], editing: "e")
        #expect(model.isEditing)
        #expect(model.name == "Trip")
        #expect(model.hasDates)
        #expect(model.startDate == Fixtures.date("2026-12-01T00:00:00Z"))
        #expect(model.endDate == Fixtures.date("2026-12-03T00:00:00Z"))
        #expect(model.isArchived)
        #expect(model.unlinkCount == 2)
        #expect(!model.canSave)
    }

    @Test func editSendsOnlyChangedFields() throws {
        let model = try model([Fixtures.event("e", name: "Trip")], editing: "e")
        model.name = "Holiday"
        #expect(model.save())
        let body = try payload()
        #expect(body["name"] == .string("Holiday"))
        #expect(body["isArchived"] == nil)
        #expect(body["startDate"] == nil)
    }

    @Test func clearingDatesSendsClear() throws {
        let model = try model(
            [Fixtures.event("e", start: "2026-12-01T12:00:00Z", end: "2026-12-03T12:00:00Z")], editing: "e")
        model.hasDates = false
        #expect(model.save())
        #expect(try payload()["clearDates"] == .bool(true))
    }

    @Test func archivingSendsFlag() throws {
        let model = try model([Fixtures.event("e")], editing: "e")
        model.isArchived = true
        #expect(model.save())
        #expect(try payload()["isArchived"] == .bool(true))
    }

    @Test func deleteRemovesEventAndUnlinksTransactions() throws {
        let model = try model([Fixtures.event("e"), Fixtures.transaction("t1", eventId: "e")], editing: "e")
        #expect(model.delete())
        #expect(try LocalReader(store: store).events().isEmpty)
        #expect(try LocalReader(store: store).transaction(id: "t1")?.eventId == nil)
    }

    @Test func deleteWithoutEditingDoesNothing() throws {
        #expect(!(try model().delete()))
    }
}
