import Foundation

protocol TokenStore: Sendable {
    func read() -> String?
    func save(_ token: String) throws
    func delete()
}
