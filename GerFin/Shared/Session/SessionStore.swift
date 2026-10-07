import Foundation
import Observation

@MainActor
@Observable
final class SessionStore {
    private(set) var isAuthenticated: Bool
    @ObservationIgnored private let tokenStore: any TokenStore

    init(tokenStore: any TokenStore) {
        self.tokenStore = tokenStore
        isAuthenticated = !(tokenStore.read() ?? "").isEmpty
    }

    func login(token: String) throws {
        try tokenStore.save(token)
        isAuthenticated = true
    }

    func logout() {
        tokenStore.delete()
        isAuthenticated = false
    }
}
