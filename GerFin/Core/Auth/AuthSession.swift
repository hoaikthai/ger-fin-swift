import Foundation
import os

/// Supplies bearer tokens to `LiveAPIClient`.
protocol AccessTokenProvider: Sendable {
    /// The token to send, refreshed first if it is about to expire; `nil` when signed out.
    func validAccessToken() async throws -> String?
    /// Called after a 401 for `rejected` (the token that was sent): returns a newer token or throws
    /// `APIError.unauthorized`. Does not rotate again if the token was already replaced.
    func refreshAfterUnauthorized(rejected: String?) async throws -> String
}

/// For the client that calls `/auth/refresh` itself (no bearer token).
struct NoAccessToken: AccessTokenProvider {
    func validAccessToken() async throws -> String? { nil }
    func refreshAfterUnauthorized(rejected: String?) async throws -> String { throw APIError.unauthorized }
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
    /// A rotated pair the store failed to save, used only while the store still holds `storeSnapshot`
    /// (a later sign-in or sign-out changes the store and wins).
    private var unsaved: (pair: TokenPair, storeSnapshot: TokenPair?)?
    private let logger = Logger(subsystem: "com.gerfin.app", category: "auth")

    init(
        store: any TokenStore, now: @escaping @Sendable () -> Date = Date.init,
        onNeedsSignIn: @escaping @Sendable () async -> Void,
        refresher: @escaping @Sendable (String) async throws -> LoginResponse
    ) {
        self.store = store
        self.now = now
        self.onNeedsSignIn = onNeedsSignIn
        self.refresher = refresher
    }

    private func latest() -> TokenPair? {
        if let unsaved, store.read() == unsaved.storeSnapshot { return unsaved.pair }
        unsaved = nil
        return store.read()
    }

    func validAccessToken() async throws -> String? {
        if let inFlight { return try await inFlight.value.accessToken }
        guard let pair = latest() else { return nil }
        if pair.refreshToken != nil, let expiry = pair.accessExpiresAt,
            expiry.timeIntervalSince(now()) < Self.refreshMargin
        {
            return try await refresh().accessToken
        }
        return pair.accessToken
    }

    func refreshAfterUnauthorized(rejected: String?) async throws -> String {
        if let inFlight { return try await inFlight.value.accessToken }
        if let rejected, let pair = latest(), pair.accessToken != rejected { return pair.accessToken }
        return try await refresh().accessToken
    }

    private func refresh() async throws -> TokenPair {
        if let inFlight { return try await inFlight.value }
        guard let refreshToken = latest()?.refreshToken else {
            await onNeedsSignIn()
            throw APIError.unauthorized
        }
        let task = Task { [now, refresher] in
            let pair = TokenPair(response: try await refresher(refreshToken), now: now())
            // The server already spent the old refresh token: keep the new pair even if saving fails.
            do {
                try self.store.save(pair)
                self.unsaved = nil
            } catch {
                self.unsaved = (pair, self.store.read())
                self.logger.error("Saving rotated tokens failed: \(String(describing: error), privacy: .public)")
            }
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
