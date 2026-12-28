import Foundation

struct ImportResult: Codable, Equatable, Sendable {
    var accountsCreated: Int
    var categoriesCreated: Int
    var eventsCreated: Int
    var transactionsCreated: Int
    var transfersCreated: Int
    var skipped: Int
}
