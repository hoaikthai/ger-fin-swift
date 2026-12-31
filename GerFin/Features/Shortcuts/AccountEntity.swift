import AppIntents
import Foundation

struct AccountEntity: AppEntity {
    struct AccountQuery: EntityQuery {
        @Dependency var services: ShortcutServices

        @MainActor
        func entities(for identifiers: [AccountEntity.ID]) async throws -> [AccountEntity] {
            AccountEntity.entities(for: identifiers, in: try services.reader.all(AccountDTO.self))
        }

        @MainActor
        func suggestedEntities() async throws -> [AccountEntity] {
            AccountEntity.listed(try services.reader.all(AccountDTO.self))
        }
    }

    static var typeDisplayRepresentation: TypeDisplayRepresentation {
        TypeDisplayRepresentation(name: "shortcuts.entity.account")
    }

    static var defaultQuery: AccountQuery { AccountQuery() }

    let id: String
    let name: String
    let currency: String

    init(_ account: AccountDTO) {
        id = account.id
        name = account.name
        currency = account.currency
    }

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(name)", subtitle: "\(currency)")
    }

    static func listed(_ accounts: [AccountDTO]) -> [AccountEntity] {
        accounts.filter(\.isActive).sortedByName().map(AccountEntity.init)
    }

    static func entities(for ids: [String], in accounts: [AccountDTO]) -> [AccountEntity] {
        let byId = Dictionary(accounts.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return ids.compactMap { byId[$0].map(AccountEntity.init) }
    }
}
