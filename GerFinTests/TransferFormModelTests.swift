import Foundation
import Testing

@testable import GerFin

@MainActor
struct TransferFormModelTests {
    static let now = Fixtures.date("2026-10-20T10:30:00Z")

    static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }()

    static let categories: [any SyncDTO] = [
        Fixtures.category("out", name: TransactionRepository.outgoingTransferCategory, type: "expense", isDefault: true),
        Fixtures.category("in", name: TransactionRepository.incomingTransferCategory, type: "income", isDefault: true),
    ]

    static let accounts: [any SyncDTO] = [
        Fixtures.account("acc-1", currency: "VND"),
        Fixtures.account("acc-2", currency: "USD"),
        Fixtures.account("acc-3", currency: "VND"),
    ]

    let store: LocalStore
    let repository: TransactionRepository

    init() throws {
        store = try Fixtures.store()
        repository = TransactionRepository(store: store, writer: ChangeWriter(store: store))
    }

    private func model(_ rows: [any SyncDTO]) throws -> TransferFormModel {
        try Fixtures.seed(store, rows)
        let model = TransferFormModel(
            reader: LocalReader(store: store), repository: repository,
            now: { Self.now }, calendar: Self.calendar)
        model.load()
        return model
    }

    @Test func accountsAreOrderedByUse() throws {
        let model = try model(
            Self.accounts + Self.categories + [
                Fixtures.transaction("a", account: "acc-3", category: "out", date: "2026-10-10T09:00:00Z"),
                Fixtures.transaction("b", account: "acc-3", category: "out", date: "2026-10-11T09:00:00Z"),
                Fixtures.transaction("c", account: "acc-2", category: "out", date: "2026-10-12T09:00:00Z"),
                Fixtures.transaction("d", account: "acc-1", category: "out", date: "2026-09-01T09:00:00Z"),
            ])

        #expect(model.accounts.map(\.id) == ["acc-3", "acc-2", "acc-1"])
        #expect(model.accountUses == ["acc-3": 2, "acc-2": 1])
    }

    private func payload(_ index: Int = 0) throws -> [String: JSONValue] {
        guard case .object(let body) = try store.changes()[index].payloadValue() else {
            Issue.record("payload is not an object")
            return [:]
        }
        return body
    }

    @Test func fromDefaultsToDefaultAccountAndToIsEmpty() throws {
        let model = try model(Self.accounts + Self.categories + [Fixtures.settings(defaultAccountId: "acc-2")])
        #expect(model.fromAccountId == "acc-2")
        #expect(model.toAccountId == nil)
        #expect(model.isAvailable)
        #expect(model.accounts.count == 3)
    }

    @Test func toAccountsLeaveOutFromAccount() throws {
        let model = try model(Self.accounts + Self.categories)
        model.fromAccountId = "acc-1"

        #expect(model.toAccounts.map(\.id) == ["acc-2", "acc-3"])
    }

    @Test func choosingToAccountAsFromClearsTo() throws {
        let model = try model(Self.accounts + Self.categories)
        model.fromAccountId = "acc-1"
        model.toAccountId = "acc-2"

        model.fromAccountId = "acc-2"

        #expect(model.toAccountId == nil)
        #expect(model.toAccounts.map(\.id) == ["acc-1", "acc-3"])
    }

    @Test func choosingAnotherFromKeepsTo() throws {
        let model = try model(Self.accounts + Self.categories)
        model.fromAccountId = "acc-1"
        model.toAccountId = "acc-2"

        model.fromAccountId = "acc-3"

        #expect(model.toAccountId == "acc-2")
    }

    @Test func sameAccountCannotSave() throws {
        let model = try model(Self.accounts + Self.categories)
        model.fromAccountId = "acc-1"
        model.toAccountId = "acc-1"
        model.amountText = "100"
        #expect(!model.canSave)
        model.toAccountId = "acc-3"
        #expect(model.canSave)
    }

    @Test func rejectsTooLongDescription() throws {
        let model = try model(Self.accounts + Self.categories)
        model.fromAccountId = "acc-1"
        model.toAccountId = "acc-3"
        model.amountText = "100"
        model.description = String(repeating: "a", count: 256)
        #expect(model.descriptionError == "Description must be 255 characters or fewer")
        #expect(!model.canSave)
        model.description = String(repeating: "a", count: 255)
        #expect(model.descriptionError == nil)
        #expect(model.canSave)
    }

    @Test func crossCurrencyRequiresReceivedAmount() throws {
        let model = try model(Self.accounts + Self.categories)
        model.fromAccountId = "acc-1"
        model.toAccountId = "acc-2"
        model.amountText = "500000"
        #expect(model.needsReceivedAmount)
        #expect(model.fromCurrency == "VND")
        #expect(model.toCurrency == "USD")
        #expect(!model.canSave)
        model.receivedText = "20"
        #expect(model.canSave)
        #expect(model.save())
        let body = try payload()
        #expect(body["destinationAmount"] == .number(20))
        #expect(body["amount"] == .number(500000))
    }

    @Test func sameCurrencySendsNoDestinationAmount() throws {
        let model = try model(Self.accounts + Self.categories)
        model.fromAccountId = "acc-1"
        model.toAccountId = "acc-3"
        model.amountText = "100"
        model.receivedText = "5"
        #expect(!model.needsReceivedAmount)
        #expect(model.save())
        #expect(try payload()["destinationAmount"] == nil)
    }

    @Test func emptyDescriptionUsesTransferText() throws {
        let model = try model(Self.accounts + Self.categories)
        model.fromAccountId = "acc-1"
        model.toAccountId = "acc-3"
        model.amountText = "100"
        model.description = "   "
        #expect(model.save())
        #expect(try payload()["description"] == .string(String(localized: "transactions.transferDescription")))
    }

    @Test func missingTransferCategoriesShowsError() throws {
        let model = try model(Self.accounts)
        model.fromAccountId = "acc-1"
        model.toAccountId = "acc-3"
        model.amountText = "100"
        #expect(!model.save())
        #expect(model.errorMessage == String(localized: "transactions.error.transferUnavailable"))
    }

    @Test func detailLoadsFromEitherLeg() throws {
        let model = try model(Self.accounts + Self.categories)
        model.fromAccountId = "acc-1"
        model.toAccountId = "acc-2"
        model.amountText = "500000"
        model.receivedText = "20"
        model.description = "Wire"
        #expect(model.save())
        let legs = try LocalReader(store: store).transactions(from: .distantPast, to: .distantFuture)
        let source = try #require(legs.first { $0.type == .expense })
        let destination = try #require(legs.first { $0.type == .income })
        let reader = LocalReader(store: store)
        let fromDestination = try #require(try TransferDetail.load(id: destination.id, reader: reader))
        let fromSource = try #require(try TransferDetail.load(id: source.id, reader: reader))
        #expect(fromDestination == fromSource)
        #expect(fromDestination.sourceId == source.id)
        #expect(fromDestination.fromAccountName == "Account acc-1")
        #expect(fromDestination.toAccountName == "Account acc-2")
        #expect(fromDestination.amount == 500000)
        #expect(fromDestination.currency == "VND")
        #expect(fromDestination.receivedAmount == 20)
        #expect(fromDestination.receivedCurrency == "USD")
        #expect(fromDestination.description == "Wire")
    }

    @Test func detailIsNilWhenLegMissing() throws {
        try Fixtures.seed(
            store,
            Self.accounts + [
                Fixtures.transaction("a", amount: -10, account: "acc-1", relatedId: "b")
            ])
        let reader = LocalReader(store: store)
        #expect(try TransferDetail.load(id: "a", reader: reader) == nil)
        #expect(try TransferDetail.load(id: "missing", reader: reader) == nil)
    }

    @Test func transferSendsSelectedEvent() throws {
        let model = try model(Self.accounts + Self.categories + [Fixtures.event("ev-1", name: "Trip")])
        model.fromAccountId = "acc-1"
        model.toAccountId = "acc-3"
        model.amountText = "1000"
        model.selectedEventId = "ev-1"
        #expect(model.save())
        #expect(try payload(0)["eventId"] == .string("ev-1"))
    }

    @Test func transferWithoutEventOmitsIt() throws {
        let model = try model(Self.accounts + Self.categories)
        model.fromAccountId = "acc-1"
        model.toAccountId = "acc-3"
        model.amountText = "1000"
        #expect(model.save())
        #expect(try payload(0)["eventId"] == nil)
    }

    static let feeCategory = Fixtures.category(
        "fee", name: TransactionRepository.feeCategory, type: "expense", isDefault: true)

    @Test func feeNeedsANonZeroAmountWhenOn() throws {
        let model = try model(Self.accounts + Self.categories + [Self.feeCategory])
        model.fromAccountId = "acc-1"
        model.toAccountId = "acc-3"
        model.amountText = "100000"
        #expect(model.showsFee)
        #expect(model.canSave)

        model.hasFee = true
        #expect(model.feeText == "")
        #expect(!model.canSave)
        model.feeText = "0"
        #expect(!model.canSave)
        model.feeText = "5000"
        #expect(model.canSave)
    }

    @Test func feeTextFollowsTheSourceCurrency() throws {
        let model = try model(Self.accounts + Self.categories + [Self.feeCategory])
        model.fromAccountId = "acc-1"
        model.feeText = "12.5"
        #expect(model.feeText == "12")
        model.fromAccountId = "acc-2"
        model.feeText = "12.5"
        #expect(model.feeText == "12.5")
    }

    @Test func saveWithFeeAddsTheFeeExpense() throws {
        let model = try model(Self.accounts + Self.categories + [Self.feeCategory])
        model.fromAccountId = "acc-1"
        model.toAccountId = "acc-3"
        model.amountText = "100000"
        model.hasFee = true
        model.feeText = "5000"

        #expect(model.save())

        let rows = try LocalReader(store: store).transactions(from: .distantPast, to: .distantFuture)
        #expect(rows.count == 3)
        let fee = try #require(rows.first { $0.categoryId == "fee" })
        #expect(fee.amount == -5000)
        #expect(fee.accountId == "acc-1")
    }

    @Test func feeOffSavesNoFee() throws {
        let model = try model(Self.accounts + Self.categories + [Self.feeCategory])
        model.fromAccountId = "acc-1"
        model.toAccountId = "acc-3"
        model.amountText = "100000"
        model.feeText = "5000"

        #expect(model.save())

        #expect(try LocalReader(store: store).transactions(from: .distantPast, to: .distantFuture).count == 2)
    }

    @Test func missingFeeCategoryHasItsOwnMessage() {
        #expect(
            TransactionFormModel.message(for: TransactionRepository.RepositoryError.missingFeeCategory)
                == String(localized: "transactions.error.feeUnavailable"))
    }

    @Test func feeIsHiddenWithoutTheFeeCategory() throws {
        let model = try model(Self.accounts + Self.categories)
        #expect(!model.showsFee)
    }

    @Test func eventOptionsListActiveEventsOnly() throws {
        let model = try model(
            Self.accounts + Self.categories + [
                Fixtures.event("a", name: "A", isArchived: true), Fixtures.event("b", name: "B"),
            ])
        #expect(model.eventOptions.map(\.id) == ["b"])
    }
}
