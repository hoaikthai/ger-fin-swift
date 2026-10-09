import Foundation

/// Supplies bearer tokens to `LiveAPIClient`.
protocol AccessTokenProvider: Sendable {
    /// The token to send, refreshed first if it is about to expire; `nil` when signed out.
    func validAccessToken() async throws -> String?
    /// Called after a 401: returns a new token or throws `APIError.unauthorized`.
    func refreshAfterUnauthorized() async throws -> String
}

/// For the client that calls `/auth/refresh` itself (no bearer token).
struct NoAccessToken: AccessTokenProvider {
    func validAccessToken() async throws -> String? { nil }
    func refreshAfterUnauthorized() async throws -> String { throw APIError.unauthorized }
}

/// Keeps the session alive with rotating refresh tokens (design §8). A rejected refresh asks the
/// user to sign in again but never deletes tokens or local data.
actor AuthSession: AccessTokenProvider {
    /// Refresh this long before the access token expires.
    static let refreshMargin: TimeInterval = 60

    private let store: any TokenStore
    private let now: @Sendable () -> Date
    private let onNeedsSignIn: @Sendable () async -> Void
    private let refresher: @Sendable (String) async throws -> LoginResponse
    private var inFlight: Task<TokenPair, any Error>?

    init(store: any TokenStore, now: @escaping @Sendable () -> Date = Date.init,
         onNeedsSignIn: @escaping @Sendable () async -> Void,
         refresher: @escaping @Sendable (String) async throws -> LoginResponse) {
        self.store = store
        self.now = now
        self.onNeedsSignIn = onNeedsSignIn
        self.refresher = refresher
    }

    func validAccessToken() async throws -> String? {
        guard let pair = store.read() else { return nil }
        if pair.refreshToken != nil, let expiry = pair.accessExpiresAt,
           expiry.timeIntervalSince(now()) < Self.refreshMargin {
            return try await refresh().accessToken
        }
        return pair.accessToken
    }

    func refreshAfterUnauthorized() async throws -> String {
        try await refresh().accessToken
    }

    private func refresh() async throws -> TokenPair {
        if let inFlight { return try await inFlight.value }
        guard let refreshToken = store.read()?.refreshToken else {
            await onNeedsSignIn()
            throw APIError.unauthorized
        }
        let task = Task { [store, now, refresher] in
            let pair = TokenPair(response: try await refresher(refreshToken), now: now())
            try store.save(pair)
            return pair
        }
        inFlight = task
        defer { inFlight = nil }
        do {
            return try await task.value
        } catch APIError.unauthorized {
            await onNeedsSignIn()
            throw APIError.unauthorized
        }
    }
}
