import Foundation
import Testing

@testable import GerFin

@MainActor
struct AccountRepositoryTests {
    let store: LocalStore
    let repository: AccountRepository

    init() throws {
        store = try Fixtures.store()
        var counter = 0
        repository = AccountRepository(
            store: store, writer: ChangeWriter(store: store),
            makeId: {
                counter += 1
                return "id-\(counter)"
            })
    }

    private func stored(_ id: String) throws -> AccountDTO {
        try #require(try store.record(.account, id: id)).decoded(AccountDTO.self)
    }

    private func payloadKeys(_ payload: JSONValue) -> Set<String> {
        guard case .object(let object) = payload else { return [] }
        return Set(object.keys)
    }

    @Test func createQueuesCreateWithStartingBalance() throws {
        let row = try repository.create(
            name: "Wallet", currency: "USD", initialBalance: 25.5, description: nil, icon: EmojiIcon.accountFallback)

        #expect(row.id == "id-1")
        let account = try stored("id-1")
        #expect(account.balance == 25.5)
        #expect(account.initialBalance == 25.5)
        #expect(account.isActive)
        let changes = try store.changes()
        #expect(changes.count == 1)
        #expect(changes[0].changeKind == .create)
        let body = try changes[0].payloadValue()
        #expect(body["name"] == .string("Wallet"))
        #expect(body["currency"] == .string("USD"))
        #expect(body["balance"] == .number(25.5))
        #expect(body["description"] == nil)
        #expect(body["initialBalance"] == nil)
        #expect(body["isActive"] == nil)
    }

    @Test func createStoresAndQueuesIcon() throws {
        try repository.create(
            name: "Piggy", currency: "USD", initialBalance: 0, description: nil, icon: "\u{1F437}")

        #expect(try stored("id-1").icon == "\u{1F437}")
        let body = try #require(try store.changes().first).payloadValue()
        #expect(body["icon"] == .string("\u{1F437}"))
    }

    @Test func iconEditStoresAndQueuesOnlyIcon() throws {
        try Fixtures.seed(store, [Fixtures.account("a", balance: 10)])

        try repository.update("a", .init(icon: "\u{1F4B3}"))

        #expect(try stored("a").icon == "\u{1F4B3}")
        let body = try #require(try store.changes().first).payloadValue()
        #expect(payloadKeys(body) == ["icon", "clientModifiedAt"])
        #expect(body["icon"] == .string("\u{1F4B3}"))
    }

    @Test func sameIconEditQueuesNothing() throws {
        var account = Fixtures.account("a", balance: 10)
        account.icon = "\u{1F4B3}"
        try Fixtures.seed(store, [account])

        try repository.update("a", .init(icon: "\u{1F4B3}"))

        #expect(try store.changes().isEmpty)
    }

    @Test func startingBalanceEditMovesBalanceAndSendsOnlyInitialBalance() throws {
        try Fixtures.seed(store, [Fixtures.account("a", balance: 1_000, initialBalance: 400)])

        try repository.update("a", .init(initialBalance: 600))

        let account = try stored("a")
        #expect(account.initialBalance == 600)
        #expect(account.balance == 1_200)
        let body = try #require(try store.changes().first).payloadValue()
        #expect(payloadKeys(body) == ["initialBalance", "clientModifiedAt"])
        #expect(body["initialBalance"] == .number(600))
    }

    @Test func startingBalanceEditWithUnknownInitialBalanceThrows() throws {
        try Fixtures.seed(store, [Fixtures.account("a", balance: 1_000)])

        #expect(throws: AccountRepository.RepositoryError.startingBalanceUnknown) {
            try repository.update("a", .init(initialBalance: 5))
        }
        #expect(try store.changes().isEmpty)
        #expect(try stored("a").balance == 1_000)
    }

    @Test func archiveSendsIsActive() throws {
        try Fixtures.seed(store, [Fixtures.account("a")])

        try repository.update("a", .init(isActive: false))

        #expect(try stored("a").isActive == false)
        let body = try #require(try store.changes().first).payloadValue()
        #expect(payloadKeys(body) == ["isActive", "clientModifiedAt"])
        #expect(body["isActive"] == .bool(false))
    }

    @Test func editSendsOnlyChangedFields() throws {
        var account = Fixtures.account("a")
        account.name = "New"
        try Fixtures.seed(store, [account])

        try repository.update("a", .init(name: "New"))
        #expect(try store.changes().isEmpty)
        #expect(try stored("a").clientModifiedAt == nil)

        try repository.update("a", .init(name: "Other"))
        let body = try #require(try store.changes().first).payloadValue()
        #expect(payloadKeys(body) == ["name", "clientModifiedAt"])
        #expect(body["name"] == .string("Other"))
        #expect(try stored("a").name == "Other")
    }

    @Test func startingBalanceEditOfUnsentAccountMergesAsBalanceIntoCreate() throws {
        try repository.create(name: "Wallet", currency: "USD", initialBalance: 100, description: nil, icon: EmojiIcon.accountFallback)

        try repository.update("id-1", .init(initialBalance: 150))

        let changes = try store.changes()
        #expect(changes.count == 1)
        #expect(changes[0].changeKind == .create)
        let body = try changes[0].payloadValue()
        #expect(payloadKeys(body) == ["name", "currency", "balance", "icon", "id", "clientModifiedAt"])
        #expect(body["balance"] == .number(150))
        let account = try stored("id-1")
        #expect(account.balance == 150)
        #expect(account.initialBalance == 150)
    }

    @Test func archiveOfUnsentAccountQueuesSeparateUpdate() throws {
        try repository.create(name: "Wallet", currency: "USD", initialBalance: 100, description: nil, icon: EmojiIcon.accountFallback)

        try repository.update("id-1", .init(isActive: false))

        let changes = try store.changes()
        #expect(changes.map(\.changeKind) == [.create, .update])
        #expect(try changes[0].payloadValue()["isActive"] == nil)
        let update = try changes[1].payloadValue()
        #expect(payloadKeys(update) == ["isActive", "clientModifiedAt"])
        #expect(update["isActive"] == .bool(false))
        #expect(try stored("id-1").isActive == false)
    }

    @Test func startingBalanceEditAfterArchivingUnsentAccountGoesIntoUpdate() throws {
        try repository.create(name: "Wallet", currency: "USD", initialBalance: 100, description: nil, icon: EmojiIcon.accountFallback)
        try repository.update("id-1", .init(isActive: false))

        try repository.update("id-1", .init(initialBalance: 150))

        let changes = try store.changes()
        #expect(changes.map(\.changeKind) == [.create, .update])
        #expect(try changes[0].payloadValue()["balance"] == .number(100))
        #expect(try changes[0].payloadValue()["initialBalance"] == nil)
        #expect(try changes[1].payloadValue()["initialBalance"] == .number(150))
        let account = try stored("id-1")
        #expect(account.balance == 150)
        #expect(account.initialBalance == 150)
    }

    @Test func deleteQueuesDelete() throws {
        try Fixtures.seed(store, [Fixtures.account("a")])

        try repository.delete("a")

        #expect(try #require(try store.record(.account, id: "a")).deletedLocally)
        let changes = try store.changes()
        #expect(changes.count == 1)
        #expect(changes[0].changeKind == .delete)
    }

    @Test func updateMissingThrowsNotFound() {
        #expect(throws: AccountRepository.RepositoryError.notFound) {
            try repository.update("missing", .init(name: "X"))
        }
    }

    private func payloads() throws -> [String] {
        try store.changes().map { String(decoding: $0.payload, as: UTF8.self) }
    }

    @Test func deletingUnsentDefaultAccountClearsDefault() throws {
        try Fixtures.seed(store, [Fixtures.settings()])
        let settings = SettingsRepository(store: store, writer: ChangeWriter(store: store))
        let created = try repository.create(
            name: "Cash", currency: "USD", initialBalance: 0, description: nil, icon: EmojiIcon.accountFallback)
        try settings.setDefaultAccount(created.id)

        try repository.delete(created.id)

        #expect(try payloads().allSatisfy { !$0.contains(created.id) })
        let row = try #require(try store.record(.userSettings, id: "settings-1")).decoded(UserSettingsDTO.self)
        #expect(row.defaultAccountId == nil)
    }

    @Test func deletingSyncedDefaultAccountClearsDefault() throws {
        try Fixtures.seed(store, [Fixtures.settings(), Fixtures.account("acc-1")])
        let settings = SettingsRepository(store: store, writer: ChangeWriter(store: store))
        try settings.setDefaultAccount("acc-1")

        try repository.delete("acc-1")
        try settings.setBaseCurrency("USD")

        #expect(try payloads().allSatisfy { !$0.contains("\"defaultAccountId\":\"acc-1\"") })
        let changes = try store.changes()
        let delete = try #require(changes.first { $0.changeKind == .delete })
        let merged = try #require(changes.first { $0.changeTarget.entity == .userSettings })
        #expect(delete.seq < merged.seq)
        let body = try merged.payloadValue()
        #expect(body["defaultAccountId"] == .string(""))
        #expect(body["baseCurrency"] == .string("USD"))
    }

    @Test func deletingOtherAccountKeepsDefault() throws {
        try Fixtures.seed(
            store,
            [
                Fixtures.settings(defaultAccountId: "acc-1"), Fixtures.account("acc-1"),
                Fixtures.account("acc-2"),
            ])

        try repository.delete("acc-2")

        let row = try #require(try store.record(.userSettings, id: "settings-1")).decoded(UserSettingsDTO.self)
        #expect(row.defaultAccountId == "acc-1")
        #expect(try store.changes().allSatisfy { $0.changeTarget.entity != .userSettings })
    }
}
