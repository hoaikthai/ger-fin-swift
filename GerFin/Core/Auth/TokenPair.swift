import Foundation

/// The bearer token plus what is needed to renew it.
struct TokenPair: Codable, Equatable, Sendable {
    var accessToken: String
    /// `nil` for a session created before refresh tokens existed.
    var refreshToken: String?
    /// `nil` when unknown (legacy token): never refreshed proactively.
    var accessExpiresAt: Date?

    init(accessToken: String, refreshToken: String? = nil, accessExpiresAt: Date? = nil) {
        self.accessToken = accessToken
        self.refreshToken = refreshToken
        self.accessExpiresAt = accessExpiresAt
    }

    init(response: LoginResponse, now: Date) {
        self.init(
            accessToken: response.accessToken, refreshToken: response.refreshToken,
            accessExpiresAt: response.expiresIn.map { now.addingTimeInterval(TimeInterval($0)) })
    }
}
