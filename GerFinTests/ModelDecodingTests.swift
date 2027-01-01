import Foundation
import Testing

@testable import GerFin

struct ModelDecodingTests {
    private func decode<T: Decodable>(_ type: T.Type, _ json: String) throws -> T {
        try JSONCoding.decoder.decode(type, from: Data(json.utf8))
    }

    @Test func decodesLoginResponse() throws {
        #expect(try decode(LoginResponse.self, #"{"access_token":"abc"}"#) == LoginResponse(accessToken: "abc"))
    }

    @Test func emptyResponseDecodesUserObjectAndMessageBodies() throws {
        _ = try decode(EmptyResponse.self, #"{"id":"u1","email":"a@b.co"}"#)
        _ = try decode(EmptyResponse.self, #"{"message":"If this email is not already registered, an account has been created."}"#)
    }

    private let transactionJSON =
        #"{"id":"t1","type":"expense","amount":-5,"description":"x","categoryId":"c","accountId":"a","transactionDate":"2026-10-05T09:00:00Z"#

    @Test func accountDecodesWithAndWithoutIcon() throws {
        let plain = try decode(AccountDTO.self, #"{"id":"a","name":"Main","currency":"VND","balance":0,"isActive":true}"#)
        let iconic = try decode(
            AccountDTO.self, #"{"id":"a","name":"Main","currency":"VND","balance":0,"isActive":true,"icon":"🐷"}"#)

        #expect(plain.icon == nil)
        #expect(EmojiIcon.account(plain) == "\u{1F3E6}")
        #expect(iconic.icon == "\u{1F437}")
        #expect(EmojiIcon.account(iconic) == "\u{1F437}")
    }

    @Test func transactionDecodesWithoutExcludedKey() throws {
        let missing = try decode(TransactionDTO.self, transactionJSON + #""}"#)
        let excluded = try decode(TransactionDTO.self, transactionJSON + #"","isExcludedFromReports":true}"#)

        #expect(missing.isExcludedFromReports == false)
        #expect(excluded.isExcludedFromReports)
    }

    @Test @MainActor func transactionEncodesExcludedKey() throws {
        var tx = Fixtures.transaction()
        tx.isExcludedFromReports = true
        let data = try JSONCoding.makeEncoder().encode(tx)

        #expect(try JSONCoding.decoder.decode(TransactionDTO.self, from: data).isExcludedFromReports)
    }

    @Test func recurringDecodesWithoutExcludedKey() throws {
        let base =
            #"{"id":"r1","type":"expense","amount":-5,"description":"x","categoryId":"c","accountId":"a","frequency":"weekly","startDate":"2026-10-05T09:00:00Z""#
        let missing = try decode(RecurringTransactionDTO.self, base + "}")
        let excluded = try decode(RecurringTransactionDTO.self, base + #","isExcludedFromReports":true}"#)

        #expect(missing.isExcludedFromReports == false)
        #expect(excluded.isExcludedFromReports)
    }

    @Test @MainActor func eventDecodesWithAndWithoutOptionalKeys() throws {
        let minimal = try decode(EventDTO.self, #"{"id":"e1","name":"Trip"}"#)
        let full = try decode(
            EventDTO.self,
            #"{"id":"e1","name":"Trip","startDate":"2026-10-01T00:00:00Z","endDate":"2026-10-09T00:00:00Z","isArchived":true,"clientModifiedAt":"2026-10-05T09:00:00Z"}"#
        )

        #expect(minimal.startDate == nil)
        #expect(minimal.endDate == nil)
        #expect(minimal.isArchived == false)
        #expect(minimal.clientModifiedAt == nil)
        #expect(full.startDate == Fixtures.date("2026-10-01T00:00:00Z"))
        #expect(full.endDate == Fixtures.date("2026-10-09T00:00:00Z"))
        #expect(full.isArchived)
        #expect(full.clientModifiedAt == Fixtures.date("2026-10-05T09:00:00Z"))
    }

    @Test func transactionDecodesWithAndWithoutEventId() throws {
        let missing = try decode(TransactionDTO.self, transactionJSON + #""}"#)
        let null = try decode(TransactionDTO.self, transactionJSON + #"","eventId":null}"#)
        let linked = try decode(TransactionDTO.self, transactionJSON + #"","eventId":"e1"}"#)

        #expect(missing.eventId == nil)
        #expect(null.eventId == nil)
        #expect(linked.eventId == "e1")
    }

    @Test func syncChangesWithoutEventsKeyDecodesEmpty() throws {
        let json =
            #"{"changes":{"accounts":[],"categories":[],"transactions":[],"budgets":[],"recurringTransactions":[],"userSettings":[]},"deleted":[],"cursor":1,"hasMore":false}"#
        let page = try decode(SyncChanges.self, json)

        #expect(page.changes.events.isEmpty)
    }

    @Test func syncChangesWithEventsStoresEventRows() throws {
        let json =
            #"{"changes":{"accounts":[],"categories":[],"transactions":[],"budgets":[],"recurringTransactions":[],"userSettings":[],"events":[{"id":"e1","name":"Trip"}]},"deleted":[],"cursor":1,"hasMore":false}"#
        let page = try decode(SyncChanges.self, json)

        #expect(page.changes.events.map(\.id) == ["e1"])
        #expect(try page.storedRows().map { $0.0 } == [.event])
        #expect(SyncEntity.event.path == "events")
    }
}
