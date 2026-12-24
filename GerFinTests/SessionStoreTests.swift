import Testing

@testable import GerFin

@MainActor
struct SessionStoreTests {
    @Test func startsSignedOutWithoutToken() {
        #expect(SessionStore(tokenStore: InMemoryTokenStore()).isAuthenticated == false)
        #expect(SessionStore(tokenStore: InMemoryTokenStore(token: "")).isAuthenticated == false)
    }

    @Test func startsSignedInWithStoredToken() {
        #expect(SessionStore(tokenStore: InMemoryTokenStore(token: "abc")).isAuthenticated)
    }

    @Test func loginStoresPairAndLogoutClearsIt() throws {
        let store = InMemoryTokenStore()
        let session = SessionStore(tokenStore: store)
        session.needsSignIn = true

        try session.login(tokens: TokenPair(accessToken: "abc", refreshToken: "r"))
        #expect(session.isAuthenticated)
        #expect(session.needsSignIn == false)
        #expect(session.refreshToken == "r")

        session.logout()
        #expect(session.isAuthenticated == false)
        #expect(store.read() == nil)
    }
}
