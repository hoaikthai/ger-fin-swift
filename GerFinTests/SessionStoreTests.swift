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

    @Test func loginStoresTokenAndLogoutClearsIt() throws {
        let store = InMemoryTokenStore()
        let session = SessionStore(tokenStore: store)

        try session.login(token: "abc")
        #expect(session.isAuthenticated)
        #expect(store.read() == "abc")

        session.logout()
        #expect(session.isAuthenticated == false)
        #expect(store.read() == nil)
    }
}
