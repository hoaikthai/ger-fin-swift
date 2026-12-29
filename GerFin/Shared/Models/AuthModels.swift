import Foundation

struct LoginRequest: Encodable, Sendable {
    let email: String
    let password: String
}

/// Reply to login and refresh.
struct LoginResponse: Decodable, Equatable, Sendable {
    let accessToken: String
    let refreshToken: String?
    /// Access token lifetime in seconds.
    let expiresIn: Int?

    init(accessToken: String, refreshToken: String? = nil, expiresIn: Int? = nil) {
        self.accessToken = accessToken
        self.refreshToken = refreshToken
        self.expiresIn = expiresIn
    }

    private enum CodingKeys: String, CodingKey {
        case accessToken = "access_token"
        case refreshToken = "refresh_token"
        case expiresIn = "expires_in"
    }
}

struct RefreshRequest: Encodable, Sendable {
    let refreshToken: String

    private enum CodingKeys: String, CodingKey { case refreshToken = "refresh_token" }
}

/// `GET /users/me`; only the fields the app needs.
struct UserProfile: Decodable, Equatable, Sendable {
    let id: String
    let email: String
}

struct RegisterRequest: Encodable, Sendable {
    let email: String
    let password: String
    let firstName: String
    let lastName: String?
}

struct ForgotPasswordRequest: Encodable, Sendable {
    let email: String
}

struct ResetPasswordRequest: Encodable, Sendable {
    let email: String
    let code: String
    let password: String
}

/// Body-agnostic reply: register returns either the created user or a generic message.
struct EmptyResponse: Decodable, Equatable, Sendable {
    init() {}
    init(from decoder: any Decoder) throws {}
}
