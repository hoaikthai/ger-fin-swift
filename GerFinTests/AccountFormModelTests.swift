import Foundation
import Testing

@testable import GerFin

@MainActor
struct AccountFormModelTests {
    let store: LocalStore
    let repository: AccountRepository

    init() throws {
        store = try Fixtures.store()
        try store.setRates(["USD": 1, "EUR": 0.9, "VND": 25_000])
        try Fixtures.seed(store, [Fixtures.settings(baseCurrency: "VND"), Fixtures.category("cat-1")])
        repository = AccountRepository(store: store, writer: ChangeWriter(store: store), makeId: { "new-id" })
    }

    private func model(_ route: AccountSheetRoute, _ rows: [any SyncDTO] = []) throws -> AccountFormModel {
        try Fixtures.seed(store, rows)
        let model = AccountFormModel(route: route, reader: LocalReader(store: store), repository: repository)
        model.load()
        return model
    }

    private func stored(_ id: String) throws -> AccountDTO {
        try #require(try store.record(.account, id: id)).decoded(AccountDTO.self)
    }

    private func payload(_ index: Int = 0) throws -> [String: JSONValue] {
        guard case .object(let body) = try store.changes()[index].payloadValue() else {
            Issue.record("payload is not an object")
            return [:]
        }
        return body
    }

    private func addPendingTransaction(account: String) throws {
        let transactions = TransactionRepository(store: store, writer: ChangeWriter(store: store))
        try transactions.create(
            type: .expense, amount: -50, description: "Lunch", categoryId: "cat-1",
            accountId: account, date: Fixtures.date("2026-10-05T09:00:00Z"))
    }

    @Test func rejectsTooLongNameAndDescription() throws {
        let model = try model(.new)
        model.name = String(repeating: "a", count: 101)
        #expect(model.nameError == "Name must be 100 characters or fewer")
        #expect(!model.canSave)
        model.name = String(repeating: "a", count: 100)
        #expect(model.nameError == nil)
        #expect(model.canSave)
        model.descriptionText = String(repeating: "b", count: 256)
        #expect(model.descriptionError == "Description must be 255 characters or fewer")
        #expect(!model.canSave)
        #expect(!model.save())
        model.descriptionText = String(repeating: "b", count: 255)
        #expect(model.descriptionError == nil)
        #expect(model.canSave)
    }

    @Test func newDefaultsToBaseCurrency() throws {
        let model = try model(.new)

        #expect(model.currency == "VND")
        #expect(model.currencies == ["EUR", "USD", "VND"])
        #expect(!model.isEditing)
        #expect(!model.canSave)
        model.name = "Cash"
        #expect(model.canSave)
    }

    @Test func rejectsStartingBalanceAboveTheLimit() throws {
        let model = try model(.new)
        model.name = "Cash"
        model.startingBalanceText = "10000000000000"

        #expect(!model.canSave)
        #expect(!model.save())
        #expect(try store.changes().isEmpty)
    }

    @Test func nameIsTrimmedAndRequired() throws {
        let model = try model(.new)

        model.name = "   "
        #expect(model.nameError == String(localized: "accounts.error.nameRequired"))
        #expect(!model.canSave)
        #expect(!model.save())

        model.name = "  Cash  "
        #expect(model.nameError == nil)
        #expect(model.save())
        #expect(try stored("new-id").name == "Cash")
        #expect(try stored("new-id").currency == "VND")
        #expect(try stored("new-id").description == nil)
    }

    @Test func startingBalanceFollowsCurrencyRules() throws {
        let model = try model(.new)

        model.startingBalanceText = "12.5"
        #expect(model.startingBalanceText == "12")
        model.currency = "USD"
        model.startingBalanceText = "12.345"
        #expect(model.startingBalanceText == "12.34")

        for text in ["", "0"] {
            let store = try Fixtures.store()
            let empty = AccountFormModel(
                route: .new, reader: LocalReader(store: store),
                repository: AccountRepository(
                    store: store, writer: ChangeWriter(store: store),
                    makeId: { "zero" }))
            empty.load()
            empty.name = "Cash"
            empty.startingBalanceText = text
            #expect(empty.save())
            let row = try #require(try store.record(.account, id: "zero")).decoded(AccountDTO.self)
            #expect(row.initialBalance == 0)
            #expect(row.balance == 0)
        }
    }

    @Test func negativeStartingBalanceIsImpossible() throws {
        let model = try model(.new)
        model.currency = "USD"
        model.name = "Cash"

        model.startingBalanceText = "-5"

        #expect(model.startingBalanceText == "5")
        #expect(model.save())
        #expect(try stored("new-id").initialBalance == 5)
    }

    @Test func editLoadsAccount() throws {
        try Fixtures.seed(store, [Fixtures.account("a", balance: 1_000, initialBalance: 400)])
        try addPendingTransaction(account: "a")

        let model = try model(.edit("a"))

        #expect(model.isEditing)
        #expect(model.name == "Account a")
        #expect(model.currency == "VND")
        #expect(model.startingBalanceText == "400")
        #expect(model.currentBalance == 950)
        #expect(!model.isArchived)
        #expect(model.isStartingBalanceEditable)
        #expect(!model.canSave)
        #expect(model.errorMessage == nil)
    }

    @Test func newAccountDefaultsToFallbackIconAndSavesPickedIcon() throws {
        let model = try model(.new)
        #expect(model.icon == "\u{1F3E6}")

        model.name = "Piggy"
        model.pickIcon("\u{1F437}")
        #expect(model.icon == "\u{1F437}")
        #expect(model.save())

        #expect(try stored("new-id").icon == "\u{1F437}")
    }

    @Test func editLoadsStoredIconAndFallsBackWhenMissing() throws {
        let withIcon = try model(.edit("a"), [Fixtures.account("a", initialBalance: 0, icon: "\u{1F437}")])
        #expect(withIcon.icon == "\u{1F437}")

        let without = try model(.edit("b"), [Fixtures.account("b", initialBalance: 0)])
        #expect(without.icon == "\u{1F3E6}")
    }

    @Test func editPickingNewIconEnablesSaveAndSendsIcon() throws {
        let model = try model(.edit("a"), [Fixtures.account("a", initialBalance: 0, icon: "\u{1F437}")])

        model.pickIcon("\u{1F437}")
        #expect(!model.canSave)

        model.pickIcon("\u{1F4B0}")
        #expect(model.canSave)
        #expect(model.save())

        let body = try payload()
        #expect(Set(body.keys) == ["icon", "clientModifiedAt"])
        #expect(body["icon"] == .string("\u{1F4B0}"))
        #expect(try stored("a").icon == "\u{1F4B0}")
    }

    @Test func editSendsOnlyChanges() throws {
        let model = try model(.edit("a"), [Fixtures.account("a", currency: "USD", initialBalance: 12.5)])
        #expect(model.startingBalanceText == "12.5")

        model.descriptionText = "Daily spending"
        #expect(model.canSave)
        #expect(model.save())

        let body = try payload()
        #expect(Set(body.keys) == ["description", "clientModifiedAt"])
        #expect(body["description"] == .string("Daily spending"))
    }

    @Test func clearingDescriptionSendsEmptyText() throws {
        var account = Fixtures.account("a", initialBalance: 0)
        account.description = "Old"
        let model = try model(.edit("a"), [account])
        #expect(model.descriptionText == "Old")

        model.descriptionText = "  "
        #expect(model.save())

        #expect(try payload()["description"] == .string(""))
    }

    @Test func editSendsStartingBalanceCurrencyAndName() throws {
        let model = try model(.edit("a"), [Fixtures.account("a", balance: 1_000, initialBalance: 400)])

        model.name = " Wallet "
        model.currency = "USD"
        model.startingBalanceText = "600"
        #expect(model.save())

        let account = try stored("a")
        #expect(account.name == "Wallet")
        #expect(account.currency == "USD")
        #expect(account.initialBalance == 600)
        #expect(Set(try payload().keys) == ["name", "currency", "initialBalance", "clientModifiedAt"])
    }

    @Test func pendingTransactionBlocksDeleteAndLocksCurrency() throws {
        try Fixtures.seed(
            store,
            [
                Fixtures.account("a", initialBalance: 0),
                Fixtures.account("b", initialBalance: 0),
                Fixtures.account("c", initialBalance: 0),
                Fixtures.recurring(account: "c"),
            ])
        try addPendingTransaction(account: "a")

        let pending = try model(.edit("a"))
        #expect(!pending.canDelete)
        #expect(pending.isCurrencyLocked)
        #expect(!pending.delete())
        #expect(try store.record(.account, id: "a")?.deletedLocally == false)

        let empty = try model(.edit("b"))
        #expect(empty.canDelete)
        #expect(!empty.isCurrencyLocked)
        #expect(empty.recurringCount == 0)

        let recurring = try model(.edit("c"))
        #expect(!recurring.canDelete)
        #expect(!recurring.isCurrencyLocked)
        #expect(recurring.recurringCount == 1)
    }

    @Test func lockedCurrencyIsNeverSent() throws {
        try Fixtures.seed(store, [Fixtures.account("a", initialBalance: 0)])
        try addPendingTransaction(account: "a")
        let model = try model(.edit("a"))

        model.currency = "USD"
        #expect(model.currency == "VND")
        model.name = "Wallet"
        #expect(model.save())

        #expect(try stored("a").currency == "VND")
        #expect(try store.changes().last?.changeKind == .update)
        #expect(try payload(1)["currency"] == nil)
    }

    @Test func deleteRemovesAccountWithoutTransactions() throws {
        let model = try model(.edit("a"), [Fixtures.account("a", initialBalance: 0)])

        #expect(model.delete())

        #expect(try store.record(.account, id: "a")?.deletedLocally == true)
    }

    @Test func startingBalanceDisabledWhenUnknown() throws {
        let model = try model(.edit("a"), [Fixtures.account("a", balance: 1_000)])

        #expect(!model.isStartingBalanceEditable)
        model.startingBalanceText = "50"
        model.name = "Wallet"
        #expect(model.save())

        let account = try stored("a")
        #expect(account.name == "Wallet")
        #expect(account.initialBalance == nil)
        #expect(account.balance == 1_000)
        #expect(Set(try payload().keys) == ["name", "clientModifiedAt"])
    }

    @Test func archiveAndRestore() throws {
        try Fixtures.seed(store, [Fixtures.account("b", initialBalance: 0, isActive: false)])
        let active = try model(.edit("a"), [Fixtures.account("a", initialBalance: 0)])

        #expect(active.archive())
        #expect(try stored("a").isActive == false)
        #expect(active.isArchived)

        let archived = try model(.edit("b"))
        #expect(archived.isArchived)
        #expect(archived.restore())
        #expect(try stored("b").isActive == true)
        #expect(!archived.isArchived)
    }

    @Test func missingAccountCloses() throws {
        let model = try model(.edit("gone"))

        #expect(model.errorMessage == String(localized: "accounts.error.notFound"))
        #expect(model.closesOnError)
        #expect(!model.canSave)
    }

    @Test func accountRemovedAfterLoadShowsNotFound() throws {
        let model = try model(.edit("a"), [Fixtures.account("a", initialBalance: 0)])
        try repository.delete("a")

        #expect(!model.archive())

        #expect(model.errorMessage == String(localized: "accounts.error.notFound"))
        #expect(!model.dismissError())
        #expect(model.errorMessage == nil)
    }

    @Test func dismissingLoadErrorClosesTheSheet() throws {
        let model = try model(.edit("gone"))

        #expect(model.dismissError())
        #expect(model.errorMessage == nil)
    }

    @Test func currencyChangeOnNewAccountChangesRules() throws {
        let model = try model(.new)
        model.currency = "USD"
        model.startingBalanceText = "12.5"

        model.currency = "VND"
        #expect(model.startingBalanceText == "12")

        model.currency = "USD"
        #expect(model.startingBalanceText == "12")
        model.startingBalanceText = "12.75"
        #expect(model.startingBalanceText == "12.75")
    }

    @Test func editSwitchToWholeOnlyCurrencyDropsDecimals() throws {
        let model = try model(.edit("a"), [Fixtures.account("a", currency: "USD", balance: 20.5, initialBalance: 12.5)])
        #expect(!model.isCurrencyLocked)

        model.currency = "VND"
        #expect(model.startingBalanceText == "12")
        #expect(model.save())

        let body = try payload()
        #expect(body["currency"] == .string("VND"))
        #expect(body["initialBalance"] == .number(12))
        let account = try stored("a")
        #expect(account.initialBalance == 12)
        #expect(account.balance == 20)
    }

    @Test func unreadableTransactionsKeepGuardsClosed() throws {
        try Fixtures.seed(store, [Fixtures.account("a", initialBalance: 0)])
        store.context.insert(
            EntityRecord(
                table: .transaction, stored: try StoredRow(Fixtures.category("bad")),
                confirmed: true))
        try store.save()

        let model = try model(.edit("a"))

        #expect(model.errorMessage == String(localized: "errors.unexpected"))
        #expect(!model.canDelete)
        #expect(model.isCurrencyLocked)
        #expect(!model.canSave)
        #expect(!model.delete())
        #expect(try store.changes().isEmpty)
    }

    @Test func storedPaddingDoesNotOpenTheFormDirty() throws {
        var account = Fixtures.account("a", initialBalance: 0)
        account.name = "Cash "
        account.description = " Daily "
        let model = try model(.edit("a"), [account])

        #expect(!model.canSave)
        #expect(!model.save())
        #expect(try store.changes().isEmpty)
    }

    @Test func archiveAndRestoreDoNothingWhenAlreadyInThatState() throws {
        try Fixtures.seed(store, [Fixtures.account("b", initialBalance: 0, isActive: false)])
        let active = try model(.edit("a"), [Fixtures.account("a", initialBalance: 0)])
        let archived = try model(.edit("b"))

        #expect(!active.restore())
        #expect(!archived.archive())

        #expect(try store.changes().isEmpty)
        #expect(!active.isArchived)
        #expect(archived.isArchived)
    }

    @Test func numberPadKeysEditTheStartingBalance() throws {
        let model = try model(.new)
        for key in [NumberPadKey.digit(5), .decimal, .thousand] { model.apply(key) }

        #expect(model.startingBalanceText == "5000")
        #expect(model.isWholeOnly)
    }
}
