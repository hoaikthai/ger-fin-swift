import Foundation

/// Sign-in and sign-out steps that touch both the token store and the local database (design §8).
@MainActor
final class SessionCoordinator {
    private let api: any APIClient
    private let session: SessionStore
    private let store: LocalStore
    private let now: () -> Date
    /// Called after a successful sign-in (the app starts a sync).
    var onSignedIn: () -> Void = {}
    /// Called before local data is wiped, so an in-flight sync can stop first.
    var beforeWipe: () async -> Void = {}

    init(api: any APIClient, session: SessionStore, store: LocalStore, now: @escaping () -> Date = Date.init) {
        self.api = api
        self.session = session
        self.store = store
        self.now = now
    }

    /// Stores the tokens, then wipes local data if it belongs to a different user.
    /// Any failure after the tokens are stored signs out again, so data is never shown unchecked.
    func signIn(with response: LoginResponse) async throws {
        try session.login(tokens: TokenPair(response: response, now: now()))
        do {
            let profile = try await api.send(Endpoints.me())
            if try store.state().ownerUserId != profile.id {
                await beforeWipe()
                try store.wipe()
                try store.state().ownerUserId = profile.id
                try store.save()
            }
        } catch {
            session.logout()
            throw error
        }
        onSignedIn()
    }

    func hasUnsyncedChanges() throws -> Bool {
        try !store.changes().isEmpty
    }

    func logOut() async throws {
        // Best effort: ending the server session early must not block signing out on this device.
        _ = try? await api.send(Endpoints.logout(refreshToken: session.refreshToken))
        await beforeWipe()
        // Wipe first: a wipe failure leaves the user signed in rather than leaving data without a session.
        try store.wipe()
        session.logout()
    }
}
