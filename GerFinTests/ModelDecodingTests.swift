import Foundation
import Testing
@testable import GerFin

struct ModelDecodingTests {
    private func decode<T: Decodable>(_ type: T.Type, _ json: String) throws -> T {
        try JSONCoding.makeDecoder().decode(type, from: Data(json.utf8))
    }

    @Test func decodesLoginResponse() throws {
        #expect(try decode(LoginResponse.self, #"{"access_token":"abc"}"#) == LoginResponse(accessToken: "abc"))
    }

    @Test func emptyResponseDecodesUserObjectAndMessageBodies() throws {
        _ = try decode(EmptyResponse.self, #"{"id":"u1","email":"a@b.co"}"#)
        _ = try decode(EmptyResponse.self, #"{"message":"If this email is not already registered, an account has been created."}"#)
    }

}
