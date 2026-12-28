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
}
