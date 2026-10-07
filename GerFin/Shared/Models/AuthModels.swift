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

struct RegisteredUser: Decodable, Equatable, Sendable {
    let id: String
    let email: String
}
