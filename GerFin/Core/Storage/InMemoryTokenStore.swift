import Foundation
import Synchronization

/// Used by UI tests (`-uiTestStubAPI`), previews and unit tests.
final class InMemoryTokenStore: TokenStore {
    private let token: Mutex<String?>

    init(token: String? = nil) {
        self.token = Mutex(token)
    }

    func read() -> String? { token.withLock { $0 } }
    func save(_ token: String) throws { self.token.withLock { $0 = token } }
    func delete() { token.withLock { $0 = nil } }
}
