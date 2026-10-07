import Foundation

struct LoginRequest: Encodable, Sendable {
    let email: String
    let password: String
}

struct LoginResponse: Decodable, Equatable, Sendable {
    let accessToken: String

    private enum CodingKeys: String, CodingKey { case accessToken = "access_token" }
}

struct RegisterRequest: Encodable, Sendable {
    let email: String
    let password: String
    let firstName: String
    let lastName: String?
}

/// Body-agnostic reply: register returns either the created user or a generic message.
struct EmptyResponse: Decodable, Equatable, Sendable {
    init() {}
    init(from decoder: any Decoder) throws {}
}
