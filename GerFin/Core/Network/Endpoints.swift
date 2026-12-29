import Foundation

enum Endpoints {
    static func login(email: String, password: String) -> Endpoint<LoginResponse> {
        Endpoint(
            method: .post, path: "auth/login",
            body: encode(LoginRequest(email: email, password: password)), requiresAuth: false)
    }

    static func register(email: String, password: String, name: PersonName) -> Endpoint<EmptyResponse> {
        let request = RegisterRequest(
            email: email, password: password,
            firstName: name.firstName, lastName: name.lastName)
        return Endpoint(method: .post, path: "auth/register", body: encode(request), requiresAuth: false)
    }

    static func forgotPassword(email: String) -> Endpoint<EmptyResponse> {
        Endpoint(
            method: .post, path: "auth/password/forgot",
            body: encode(ForgotPasswordRequest(email: email)), requiresAuth: false)
    }

    static func resetPassword(email: String, code: String, password: String) -> Endpoint<EmptyResponse> {
        Endpoint(
            method: .post, path: "auth/password/reset",
            body: encode(ResetPasswordRequest(email: email, code: code, password: password)), requiresAuth: false)
    }

    static func refresh(token: String) -> Endpoint<LoginResponse> {
        Endpoint(method: .post, path: "auth/refresh", body: encode(RefreshRequest(refreshToken: token)), requiresAuth: false)
    }

    /// Sending the refresh token also ends that refresh session on the server.
    static func logout(refreshToken: String?) -> Endpoint<EmptyResponse> {
        Endpoint(method: .post, path: "auth/logout", body: refreshToken.flatMap { encode(RefreshRequest(refreshToken: $0)) })
    }

    static func me() -> Endpoint<UserProfile> {
        Endpoint(method: .get, path: "users/me")
    }

    static func syncChanges(cursor: Int64, limit: Int = 500) -> Endpoint<SyncChanges> {
        Endpoint(
            method: .get, path: "sync/changes",
            queryItems: [
                URLQueryItem(name: "cursor", value: String(cursor)),
                URLQueryItem(name: "limit", value: String(limit)),
            ])
    }

    static func exchangeRates() -> Endpoint<[ExchangeRateDTO]> {
        Endpoint(method: .get, path: "currencies/rates")
    }

    /// A queued change sent to its REST endpoint; the reply is kept as JSON.
    static func push(_ method: HTTPMethod, _ path: String, body: JSONValue?) -> Endpoint<JSONValue> {
        Endpoint(method: method, path: path, body: body.flatMap { try? $0.data() })
    }

    private static func encode(_ value: some Encodable) -> Data? {
        try? JSONCoding.makeEncoder().encode(value)
    }
}
