import Foundation
import Synchronization

/// Used by UI tests (`-uiTestStubAPI`), previews and unit tests.
final class InMemoryTokenStore: TokenStore {
    private let tokens: Mutex<TokenPair?>

    init(tokens: TokenPair? = nil) {
        self.tokens = Mutex(tokens)
    }

    /// A legacy-style session with only an access token; empty or `nil` means signed out.
    convenience init(token: String?) {
        self.init(tokens: token.flatMap { $0.isEmpty ? nil : TokenPair(accessToken: $0) })
    }

    func read() -> TokenPair? { tokens.withLock { $0 } }
    func save(_ tokens: TokenPair) throws { self.tokens.withLock { $0 = tokens } }
    func delete() { tokens.withLock { $0 = nil } }
}
