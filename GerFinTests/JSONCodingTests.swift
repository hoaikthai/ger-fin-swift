import Foundation
import Testing

@testable import GerFin

struct JSONCodingTests {
    private static let tenThirtyUTC: TimeInterval = 1_705_314_600  // 2024-01-15T10:30:00Z

    @Test(arguments: [
        ("2024-01-15T10:30:00Z", 0.0),
        ("2024-01-15T17:30:00+07:00", 0.0),
        ("2024-01-15T10:30:00.5Z", 0.5),
        ("2024-01-15T10:30:00.123456Z", 0.123456),
        ("2024-01-15T17:30:00.123456789+07:00", 0.123456789),
    ])
    func parsesGoTimestamps(string: String, fraction: Double) throws {
        let date = try #require(JSONCoding.parseDate(string))
        #expect(abs(date.timeIntervalSince1970 - (Self.tenThirtyUTC + fraction)) < 0.001)
    }

    @Test func parsesDateOnlyAsUTCMidnight() throws {
        let date = try #require(JSONCoding.parseDate("2026-10-01"))
        #expect(date.timeIntervalSince1970 == 1_790_812_800)
    }

    @Test func rejectsGarbage() {
        #expect(JSONCoding.parseDate("not a date") == nil)
    }

    @Test func errorBodyAcceptsStringMessage() throws {
        let json = #"{"statusCode":409,"message":"email already exists","error":"Conflict"}"#
        #expect(try JSONDecoder().decode(ErrorBody.self, from: Data(json.utf8)).message == "email already exists")
    }

    @Test func errorBodyJoinsArrayMessage() throws {
        let json = #"{"statusCode":400,"message":["email must be an email","password should not be empty"],"error":"Bad Request"}"#
        #expect(
            try JSONDecoder().decode(ErrorBody.self, from: Data(json.utf8)).message
                == "email must be an email\npassword should not be empty")
    }
}
