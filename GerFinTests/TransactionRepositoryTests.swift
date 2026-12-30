import Foundation
import Testing

@testable import GerFin

@MainActor
struct TransactionRepositoryTests {
    let store: LocalStore
    let repository: TransactionRepository

    init() throws {
        store = try Fixtures.store()
        var counter = 0
        repository = TransactionRepository(
            store: store, writer: ChangeWriter(store: store),
            makeId: {
                counter += 1
                return "id-\(counter)"
            })
    }

    private func payload(_ index: Int = 0) throws -> JSONValue {
        try store.changes()[index].payloadValue()
    }

    @Test func generatedIdsAreLowercase() {
        let id = TransactionRepository.newId()
        #expect(id == id.lowercased())
        #expect(UUID(uuidString: id) != nil)
    }

    @Test func createSendsRecurringLink() throws {
        let date = Fixtures.date("2026-10-09T12:00:00Z")
        let linked = try repository.create(
            type: .expense, amount: -1, description: "a", categoryId: "c",
            accountId: "a", date: date, recurringTransactionId: "rec-1")
        let plain = try repository.create(
            type: .expense, amount: -1, description: "b", categoryId: "c",
            accountId: "a", date: date)

        #expect(linked.recurringTransactionId == "rec-1")
        #expect(try payload(0)["recurringTransactionId"] == .string("rec-1"))
        #expect(plain.recurringTransactionId == nil)
        #expect(try payload(1)["recurringTransactionId"] == nil)
    }

    @Test func createSendsExcludedFlag() throws {
        let date = Fixtures.date("2026-10-09T12:00:00Z")
        let excluded = try repository.create(
            type: .expense, amount: -1, description: "a", categoryId: "c",
            accountId: "a", date: date, isExcludedFromReports: true)
        let plain = try repository.create(
            type: .expense, amount: -1, description: "b", categoryId: "c",
            accountId: "a", date: date)

        #expect(excluded.isExcludedFromReports)
        #expect(try payload(0)["isExcludedFromReports"] == .bool(true))
        #expect(try #require(try store.record(.transaction, id: excluded.id)).decoded(TransactionDTO.self).isExcludedFromReports)
        #expect(!plain.isExcludedFromReports)
        #expect(try payload(1)["isExcludedFromReports"] == .bool(false))
    }

    @Test func updateSendsOnlyChangedExcludedFlag() throws {
        try Fixtures.seed(store, [Fixtures.transaction("t1")])

        try repository.update("t1", .init(isExcludedFromReports: true))

        let body = try payload()
        #expect(body["isExcludedFromReports"] == .bool(true))
        #expect(body["amount"] == nil)
        #expect(try #require(try store.record(.transaction, id: "t1")).decoded(TransactionDTO.self).isExcludedFromReports)
    }

    @Test func updateWithoutExcludedFlagOmitsIt() throws {
        try Fixtures.seed(store, [Fixtures.transaction("t1")])

        try repository.update("t1", .init(amount: -5))

        #expect(try payload()["isExcludedFromReports"] == nil)
    }

    @Test func excludedTransactionStillChangesBalance() throws {
        let reader = LocalReader(store: store)
        try Fixtures.seed(store, [Fixtures.account("a", balance: 1_000)])

        try repository.create(
            type: .expense, amount: -40, description: "x", categoryId: "c",
            accountId: "a", date: Fixtures.date("2026-10-09T12:00:00Z"), isExcludedFromReports: true)

        let balances = AccountBalances.current(try reader.all(AccountDTO.self), pending: try reader.pendingEffects())
        #expect(balances["a"] == 960)
    }

    @Test func createQueuesFullCreateBody() throws {
        let date = Fixtures.date("2026-10-09T12:00:00Z")
        let row = try repository.create(
            type: .expense, amount: -45_000, description: "Lunch",
            categoryId: "cat-1", accountId: "acc-1", date: date)

        #expect(row.id == "id-1")
        let body = try payload()
        #expect(body["type"] == .string("expense"))
        #expect(body["amount"] == .number(-45_000))
        #expect(body["categoryId"] == .string("cat-1"))
        #expect(body["accountId"] == .string("acc-1"))
        #expect(body["transactionDate"] == .date(date))
        #expect(body["id"] == .string("id-1"))
    }

    @Test func updateSendsOnlyEditedFields() throws {
        try Fixtures.seed(store, [Fixtures.transaction("t1")])

        try repository.update("t1", .init(description: "Dinner"))

        let body = try payload()
        #expect(body["description"] == .string("Dinner"))
        #expect(body["amount"] == nil)
        #expect(try #require(try store.record(.transaction, id: "t1")).decoded(TransactionDTO.self).description == "Dinner")
    }

    @Test func updateOfMissingTransactionThrows() {
        #expect(throws: TransactionRepository.RepositoryError.notFound) {
            try repository.update("missing", .init(amount: 1))
        }
    }

    @Test func transferBuildsLinkedLegsWithDefaultCategories() throws {
        try Fixtures.seed(
            store,
            [
                Fixtures.category("out", name: TransactionRepository.outgoingTransferCategory, type: "expense", isDefault: true),
                Fixtures.category("in", name: TransactionRepository.incomingTransferCategory, type: "income", isDefault: true),
            ])
        let date = Fixtures.date("2026-10-09T12:00:00Z")

        let legs = try repository.transfer(
            from: "acc-1", to: "acc-2", amount: 100, destinationAmount: 4,
            description: "Move", date: date)

        #expect(legs.source.amount == -100)
        #expect(legs.source.categoryId == "out")
        #expect(legs.source.relatedTransactionId == legs.destination.id)
        #expect(legs.destination.amount == 4)
        #expect(legs.destination.categoryId == "in")
        #expect(legs.destination.accountId == "acc-2")
        let body = try payload()
        #expect(body["sourceAccountId"] == .string("acc-1"))
        #expect(body["destinationAccountId"] == .string("acc-2"))
        #expect(body["amount"] == .number(100))
        #expect(body["destinationAmount"] == .number(4))
        #expect(body["relatedId"] == .string(legs.destination.id))
    }

    @Test func createSendsEventId() throws {
        let date = Fixtures.date("2026-10-09T12:00:00Z")
        let linked = try repository.create(
            type: .expense, amount: -1, description: "a", categoryId: "c",
            accountId: "a", date: date, eventId: "ev-1")
        let plain = try repository.create(
            type: .expense, amount: -1, description: "b", categoryId: "c",
            accountId: "a", date: date)

        #expect(linked.eventId == "ev-1")
        #expect(try payload(0)["eventId"] == .string("ev-1"))
        #expect(plain.eventId == nil)
        #expect(try payload(1)["eventId"] == nil)
    }

    @Test func updateSetEventIdSendsEventId() throws {
        try Fixtures.seed(store, [Fixtures.transaction("t1")])
        try repository.update("t1", TransactionRepository.Edit(eventId: .set("ev-1")))

        let row = try #require(try store.record(.transaction, id: "t1")).decoded(TransactionDTO.self)
        #expect(row.eventId == "ev-1")
        let body = try payload()
        #expect(body["eventId"] == .string("ev-1"))
        #expect(body["clearEventId"] == .bool(false))
    }

    @Test func updateClearEventIdSendsOnlyClearFlag() throws {
        try Fixtures.seed(store, [Fixtures.transaction("t1", eventId: "ev-1")])
        try repository.update("t1", TransactionRepository.Edit(eventId: .clear))

        let row = try #require(try store.record(.transaction, id: "t1")).decoded(TransactionDTO.self)
        #expect(row.eventId == nil)
        let body = try payload()
        #expect(body["clearEventId"] == .bool(true))
        #expect(body["eventId"] == .null)
    }

    private func queued() throws -> [String] {
        try store.changes().map { "\($0.changeKind.rawValue) \($0.changeTarget.rawValue) \($0.rowId)" }
    }

    @Test func linkToLaterUnsentEventIsQueuedAfterTheEventCreate() throws {
        let tx = try repository.create(
            type: .expense, amount: -1, description: "a", categoryId: "c",
            accountId: "a", date: Fixtures.date("2026-10-09T12:00:00Z"))
        try ChangeWriter(store: store).create(Fixtures.event("ev-1"), body: .object(["name": .string("Trip")]))

        try repository.update(tx.id, TransactionRepository.Edit(eventId: .set("ev-1")))

        #expect(try queued() == ["create transaction \(tx.id)", "create event ev-1", "update transaction \(tx.id)"])
        try #require(try store.changes().count == 3)
        #expect(try payload(0)["eventId"] == nil)
        #expect(try payload(2)["eventId"] == .string("ev-1"))
    }

    @Test func linkToLaterUnsentEventMovesAnEarlierUpdateAfterTheEventCreate() throws {
        try Fixtures.seed(store, [Fixtures.transaction("t1")])
        try repository.update("t1", TransactionRepository.Edit(description: "edited"))
        try ChangeWriter(store: store).create(Fixtures.event("ev-1"), body: .object(["name": .string("Trip")]))

        try repository.update("t1", TransactionRepository.Edit(eventId: .set("ev-1")))

        #expect(try queued() == ["create event ev-1", "update transaction t1"])
        try #require(try store.changes().count == 2)
        #expect(try payload(1)["description"] == .string("edited"))
        #expect(try payload(1)["eventId"] == .string("ev-1"))
    }

    @Test func linkToSyncedEventStillMergesIntoTheCreate() throws {
        try Fixtures.seed(store, [Fixtures.event("ev-1")])
        let tx = try repository.create(
            type: .expense, amount: -1, description: "a", categoryId: "c",
            accountId: "a", date: Fixtures.date("2026-10-09T12:00:00Z"))

        try repository.update(tx.id, TransactionRepository.Edit(eventId: .set("ev-1")))

        #expect(try queued() == ["create transaction \(tx.id)"])
        #expect(try payload(0)["eventId"] == .string("ev-1"))
    }

    @Test func setThenClearBeforeSyncMergesIntoNeutralClear() throws {
        try Fixtures.seed(store, [Fixtures.transaction("t1")])
        try repository.update("t1", TransactionRepository.Edit(eventId: .set("ev-1")))
        try repository.update("t1", TransactionRepository.Edit(eventId: .clear))

        #expect(try store.changes().count == 1)
        let body = try payload()
        #expect(body["eventId"] == .null)
        #expect(body["clearEventId"] == .bool(true))
    }

    @Test func clearThenSetBeforeSyncMergesIntoNeutralSet() throws {
        try Fixtures.seed(store, [Fixtures.transaction("t1", eventId: "ev-0")])
        try repository.update("t1", TransactionRepository.Edit(eventId: .clear))
        try repository.update("t1", TransactionRepository.Edit(eventId: .set("ev-1")))

        #expect(try store.changes().count == 1)
        let body = try payload()
        #expect(body["eventId"] == .string("ev-1"))
        #expect(body["clearEventId"] == .bool(false))
    }

    @Test func transferSendsEventIdAndStoresItOnBothLegs() throws {
        try Fixtures.seed(
            store,
            [
                Fixtures.category("out", name: TransactionRepository.outgoingTransferCategory, type: "expense", isDefault: true),
                Fixtures.category("in", name: TransactionRepository.incomingTransferCategory, type: "income", isDefault: true),
            ])

        let legs = try repository.transfer(
            from: "acc-1", to: "acc-2", amount: 100, description: "Move",
            date: Fixtures.date("2026-10-09T12:00:00Z"), eventId: "ev-1")

        #expect(legs.source.eventId == "ev-1")
        #expect(legs.destination.eventId == "ev-1")
        #expect(try payload()["eventId"] == .string("ev-1"))
        for id in [legs.source.id, legs.destination.id] {
            let row = try #require(try store.record(.transaction, id: id)).decoded(TransactionDTO.self)
            #expect(row.eventId == "ev-1")
        }
    }

    @Test func transferWithoutDefaultCategoriesThrows() {
        #expect(throws: TransactionRepository.RepositoryError.missingTransferCategories) {
            try repository.transfer(from: "a", to: "b", amount: 1, description: "x", date: .now)
        }
    }

    private static let transferCategories: [any SyncDTO] = [
        Fixtures.category("out", name: TransactionRepository.outgoingTransferCategory, type: "expense", isDefault: true),
        Fixtures.category("in", name: TransactionRepository.incomingTransferCategory, type: "income", isDefault: true),
    ]

    private static let feeCategory = Fixtures.category(
        "fee", name: TransactionRepository.feeCategory, type: "expense", isDefault: true)

    @Test func transferWithFeeAddsAnExpenseOnTheSourceAccount() throws {
        try Fixtures.seed(store, Self.transferCategories + [Self.feeCategory])
        let date = Fixtures.date("2026-10-09T12:00:00Z")

        let legs = try repository.transfer(
            from: "acc-1", to: "acc-2", amount: 100_000, description: "Move", date: date, eventId: "ev-1",
            fee: 5_000)

        let rows = try store.records(.transaction).map { try $0.decoded(TransactionDTO.self) }
        #expect(rows.count == 3)
        let fee = try #require(rows.first { $0.id != legs.source.id && $0.id != legs.destination.id })
        #expect(fee.type == .expense)
        #expect(fee.amount == -5_000)
        #expect(fee.categoryId == "fee")
        #expect(fee.accountId == "acc-1")
        #expect(fee.transactionDate == date)
        #expect(fee.eventId == "ev-1")
        #expect(fee.description == String(localized: "transactions.transferFee.description"))
        #expect(fee.relatedTransactionId == nil)
        #expect(try queued() == ["create transfer \(legs.source.id)", "create transaction \(fee.id)"])
    }

    @Test func transferWithFeeIsSavedInOneWrite() throws {
        try Fixtures.seed(store, Self.transferCategories + [Self.feeCategory])
        let before = store.revision

        _ = try repository.transfer(
            from: "acc-1", to: "acc-2", amount: 100_000, description: "Move", date: .now, fee: 5_000)

        #expect(store.revision == before + 1)
        #expect(try store.records(.transaction).count == 3)
        #expect(try store.changes().count == 2)
    }

    @Test func transferWithFeeWithoutFeeCategoryWritesNothing() throws {
        try Fixtures.seed(store, Self.transferCategories)

        #expect(throws: TransactionRepository.RepositoryError.missingFeeCategory) {
            try repository.transfer(
                from: "acc-1", to: "acc-2", amount: 100, description: "x", date: .now, fee: 5)
        }
        #expect(try store.records(.transaction).isEmpty)
        #expect(try store.changes().isEmpty)
    }

    @Test func transferWithoutFeeWritesOnlyTheTwoLegs() throws {
        try Fixtures.seed(store, Self.transferCategories + [Self.feeCategory])

        try repository.transfer(from: "acc-1", to: "acc-2", amount: 100, description: "x", date: .now)

        #expect(try store.records(.transaction).count == 2)
    }

    @Test func feeCategoryIdMatchesOnlyTheDefaultExpenseCategory() throws {
        try Fixtures.seed(
            store,
            [
                Fixtures.category("user", name: TransactionRepository.feeCategory, type: "expense"),
                Fixtures.category("income", name: TransactionRepository.feeCategory, type: "income", isDefault: true),
            ])
        #expect(try repository.feeCategoryId() == nil)

        try Fixtures.seed(store, [Self.feeCategory])
        #expect(try repository.feeCategoryId() == "fee")
    }

    @Test func deleteQueuesDelete() throws {
        try Fixtures.seed(store, [Fixtures.transaction("t1")])
        try repository.delete("t1")
        #expect(try store.changes().first?.changeKind == .delete)
    }

    @Test(arguments: ["0.1", "12345678901.23", "-9999999999999.99"])
    func createPayloadSendsAmountAsExactJSONNumber(text: String) throws {
        let amount = try #require(Decimal(string: text))
        try repository.create(
            type: .expense, amount: amount, description: "a", categoryId: "c", accountId: "a",
            date: Fixtures.date("2026-10-09T12:00:00Z"))

        let queued = String(decoding: try store.changes()[0].payload, as: UTF8.self)
        let sent = String(decoding: try payload().data(), as: UTF8.self)
        for json in [queued, sent] {
            #expect(json.contains(#""amount":\#(text),"#) || json.contains(#""amount":\#(text)}"#))
        }
    }
}
