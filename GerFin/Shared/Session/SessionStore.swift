import Foundation
import Observation

@MainActor
@Observable
final class SessionStore {
    private(set) var isAuthenticated: Bool
    /// The refresh token was rejected: sync is paused until the user signs in again (data is kept).
    var needsSignIn = false
    @ObservationIgnored private let tokenStore: any TokenStore

    init(tokenStore: any TokenStore) {
        self.tokenStore = tokenStore
        isAuthenticated = !(tokenStore.read()?.accessToken.isEmpty ?? true)
    }

    var refreshToken: String? { tokenStore.read()?.refreshToken }

    func login(tokens: TokenPair) throws {
        try tokenStore.save(tokens)
        isAuthenticated = true
        needsSignIn = false
    }

    func logout() {
        tokenStore.delete()
        isAuthenticated = false
        needsSignIn = false
    }
}
