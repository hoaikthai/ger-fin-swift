import Foundation

protocol TokenStore: Sendable {
    func read() -> TokenPair?
    func save(_ tokens: TokenPair) throws
    func delete()
}
