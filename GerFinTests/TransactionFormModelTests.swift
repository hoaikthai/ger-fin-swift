import Foundation
import Testing
@testable import GerFin

@MainActor
struct TransactionFormModelTests {
    static let now = Fixtures.date("2026-10-20T10:30:00Z")

    static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }()

    static let categories: [any SyncDTO] = [
        Fixtures.category("food", name: "Food"),
        Fixtures.category("coffee", name: "Coffee"),
        Fixtures.category("taxi", name: "Taxi"),
        Fixtures.category("out", name: TransactionRepository.outgoingTransferCategory, type: "expense", isDefault: true),
        Fixtures.category("salary", name: "Salary", type: "income"),
        Fixtures.category("in", name: TransactionRepository.incomingTransferCategory, type: "income", isDefault: true),
    ]

    static let accounts: [any SyncDTO] = [
        Fixtures.account("acc-1", currency: "VND"),
        Fixtures.account("acc-2", currency: "USD"),
    ]

    let store: LocalStore
    let repository: TransactionRepository

    init() throws {
        store = try Fixtures.store()
        repository = TransactionRepository(store: store, writer: ChangeWriter(store: store))
    }

    private func model(_ rows: [any SyncDTO], editingId: String? = nil,
                       type: TransactionType = .expense) throws -> TransactionFormModel {
        try Fixtures.seed(store, rows)
        let model = TransactionFormModel(reader: LocalReader(store: store), repository: repository,
                                         editingId: editingId, type: type, now: { Self.now },
                                         calendar: Self.calendar)
        model.load()
        return model
    }

    private func payload(_ index: Int = 0) throws -> [String: JSONValue] {
        guard case .object(let body) = try store.changes()[index].payloadValue() else {
            Issue.record("payload is not an object")
            return [:]
        }
        return body
    }

    private static func defaultAccount(_ rows: [any SyncDTO]) throws -> String? {
        let store = try Fixtures.store()
        try Fixtures.seed(store, rows)
        let model = TransactionFormModel(reader: LocalReader(store: store),
                                         repository: TransactionRepository(store: store, writer: ChangeWriter(store: store)),
                                         now: { now }, calendar: calendar)
        model.load()
        return model.accountId
    }

    @Test func defaultsToSettingsAccountThenLatestThenFirst() throws {
        #expect(try Self.defaultAccount(Self.accounts + [Fixtures.settings(defaultAccountId: "acc-2")]) == "acc-2")
        #expect(try Self.defaultAccount(Self.accounts + [
            Fixtures.account("acc-3"),
            Fixtures.account("acc-4", isActive: false),
            Fixtures.settings(defaultAccountId: "acc-4"),
            Fixtures.transaction("old", account: "acc-1", date: "2026-10-01T09:00:00Z"),
            Fixtures.transaction("new", account: "acc-3", date: "2026-10-10T09:00:00Z"),
        ]) == "acc-3")
        #expect(try Self.defaultAccount([
            Fixtures.account("acc-2"),
            Fixtures.account("acc-0", isActive: false),
            Fixtures.account("acc-1"),
        ]) == "acc-1")
    }

    @Test func gridHasTypeCategoriesWithoutTransfersOrderedByRecentUse() throws {
        let model = try model(Self.accounts + Self.categories + [
            Fixtures.transaction("c1", category: "coffee", date: "2026-10-10T09:00:00Z"),
            Fixtures.transaction("c2", category: "coffee", date: "2026-10-11T09:00:00Z"),
            Fixtures.transaction("t1", category: "taxi", date: "2026-09-01T09:00:00Z"),
            Fixtures.transaction("f1", category: "food", date: "2026-07-01T09:00:00Z"),
            Fixtures.transaction("f2", category: "food", date: "2026-07-02T09:00:00Z"),
            Fixtures.transaction("f3", category: "food", date: "2026-07-03T09:00:00Z"),
        ])

        #expect(model.categories.map(\.name) == ["Coffee", "Taxi", "Food"])
        #expect(model.categories.first?.symbol == CategoryIcon.symbol(for: "Coffee"))
    }

    @Test func switchingTypeClearsCategoryAndShowsIncomeCategories() throws {
        let model = try model(Self.accounts + Self.categories)
        model.categoryId = "food"

        model.type = .income

        #expect(model.categoryId == nil)
        #expect(model.categories.map(\.name) == ["Salary"])
    }

    @Test func saveDisabledForZeroAmount() throws {
        let model = try model(Self.accounts + Self.categories)
        model.categoryId = "food"
        model.amountText = "0"
        #expect(!model.canSave)

        model.amountText = "1"
        #expect(model.canSave)
    }

    @Test func savesExpenseAsNegativeWithCategoryNameAsDescription() throws {
        let model = try model(Self.accounts + Self.categories)
        model.amountText = "45000"
        model.categoryId = "coffee"

        #expect(model.save())

        let body = try payload()
        #expect(body["type"] == .string("expense"))
        #expect(body["amount"] == .number(-45_000))
        #expect(body["description"] == .string("Coffee"))
        #expect(body["categoryId"] == .string("coffee"))
        #expect(body["accountId"] == .string("acc-1"))
    }

    @Test func savesIncomeAsPositive() throws {
        let model = try model(Self.accounts + Self.categories, type: .income)
        model.amountText = "100"
        model.categoryId = "salary"
        model.description = "  Pay  "

        #expect(model.save())

        let body = try payload()
        #expect(body["type"] == .string("income"))
        #expect(body["amount"] == .number(100))
        #expect(body["description"] == .string("Pay"))
    }

    @Test func pickedDayKeepsCurrentTimeOfDay() throws {
        let model = try model(Self.accounts + Self.categories)
        model.amountText = "45000"
        model.categoryId = "food"
        model.date = Fixtures.date("2026-10-18T00:00:00Z")

        #expect(model.save())

        #expect(try payload()["transactionDate"] == .date(Fixtures.date("2026-10-18T10:30:00Z")))
    }

    @Test func noActiveAccountsMeansUnavailable() throws {
        let model = try model([Fixtures.account("acc-1", isActive: false)] + Self.categories)
        #expect(!model.isAvailable)
        #expect(model.accounts.isEmpty)
    }

    @Test func editLoadsRowAndSendsOnlyChangedFields() throws {
        let model = try model(Self.accounts + Self.categories + [Fixtures.transaction("tx-1", category: "food")],
                              editingId: "tx-1")

        #expect(model.isEditing)
        #expect(model.amountText == "50000")
        #expect(model.type == .expense)
        #expect(model.categoryId == "food")
        #expect(model.accountId == "acc-1")
        #expect(model.description == "Lunch")
        #expect(model.date == Fixtures.date("2026-10-05T09:00:00Z"))

        model.description = "Dinner"
        #expect(model.canSave)
        #expect(model.save())

        let body = try payload()
        #expect(Set(body.keys) == ["description", "clientModifiedAt"])
        #expect(body["description"] == .string("Dinner"))
    }

    @Test func editChangingTypeSendsCategoryAndSignedAmount() throws {
        let model = try model(Self.accounts + Self.categories + [Fixtures.transaction("tx-1", category: "food")],
                              editingId: "tx-1")

        model.type = .income
        #expect(!model.canSave)
        model.categoryId = "salary"
        #expect(model.save())

        let body = try payload()
        #expect(body["type"] == .string("income"))
        #expect(body["categoryId"] == .string("salary"))
        #expect(body["amount"] == .number(50_000))
    }

    @Test func editWithNoChangeCannotSave() throws {
        let model = try model(Self.accounts + Self.categories + [Fixtures.transaction("tx-1", category: "food")],
                              editingId: "tx-1")
        #expect(!model.canSave)
    }

    @Test func pickingSameDayIsNotAChange() throws {
        let model = try model(Self.accounts + Self.categories + [Fixtures.transaction("tx-1", category: "food")],
                              editingId: "tx-1")
        model.date = Fixtures.date("2026-10-05T00:00:00Z")
        #expect(!model.canSave)
    }

    @Test func editKeepsInactiveCurrentAccount() throws {
        let model = try model([Fixtures.account("acc-1", isActive: false), Fixtures.account("acc-2")]
                              + Self.categories + [Fixtures.transaction("tx-1", category: "food")],
                              editingId: "tx-1")

        #expect(model.isAvailable)
        #expect(model.accounts.map(\.id) == ["acc-1", "acc-2"])
        #expect(model.accountId == "acc-1")
    }

    @Test func editKeepsCategoryMissingFromGrid() throws {
        let model = try model(Self.accounts + Self.categories + [Fixtures.transaction("tx-1", category: "out")],
                              editingId: "tx-1")

        #expect(model.categories.map(\.id).contains("out"))
        #expect(model.categoryId == "out")
    }

    @Test func changingToVNDAccountDropsDecimals() throws {
        let model = try model(Self.accounts + Self.categories)
        model.accountId = "acc-2"
        model.amountText = "12.5"
        #expect(model.currency == "USD")

        model.accountId = "acc-1"

        #expect(model.amountText == "12")
        #expect(model.currency == "VND")
    }

    @Test func saveOfDeletedRowShowsNotFound() throws {
        let model = try model(Self.accounts + Self.categories + [Fixtures.transaction("tx-1", category: "food")],
                              editingId: "tx-1")
        model.description = "Dinner"
        try repository.delete("tx-1")

        #expect(!model.save())
        #expect(model.errorMessage == String(localized: "transactions.error.notFound"))
    }

    @Test func editOfMissingRowIsUnavailable() throws {
        let model = try model(Self.accounts + Self.categories, editingId: "missing")

        #expect(model.errorMessage == String(localized: "transactions.error.notFound"))
        #expect(!model.isAvailable)
    }

    @Test func dateLimitIsTodayForNewTransaction() throws {
        let model = try model(Self.accounts + Self.categories)

        #expect(model.latestDate == Self.now)
    }

    @Test func editOfFutureRowKeepsItsDateInRange() throws {
        let future = Fixtures.transaction("tx-1", category: "food", date: "2026-11-02T09:00:00Z")
        let model = try model(Self.accounts + Self.categories + [future], editingId: "tx-1")

        #expect(model.latestDate == Fixtures.date("2026-11-02T09:00:00Z"))
        #expect(!model.canSave)
    }

    @Test func deleteRemovesRow() throws {
        let model = try model(Self.accounts + Self.categories + [Fixtures.transaction("tx-1", category: "food")],
                              editingId: "tx-1")

        #expect(model.delete())

        #expect(try LocalReader(store: store).transaction(id: "tx-1") == nil)
    }

    @Test func cannotSaveEmptyDescriptionWithoutLocalCategory() throws {
        let model = try model(Self.accounts + Self.categories + [Fixtures.transaction("tx-1", category: "ghost")],
                              editingId: "tx-1")
        model.description = "  "
        #expect(!model.canSave)
        #expect(!model.save())
        #expect(try store.changes().isEmpty)
    }

    @Test func editOfHighPrecisionAmountIsNotAChange() throws {
        let model = try model(Self.accounts + Self.categories
                              + [Fixtures.transaction("tx-1", amount: -12.345, account: "acc-2", category: "food")],
                              editingId: "tx-1")
        #expect(!model.canSave)

        model.description = "Dinner"
        #expect(model.save())
        let body = try payload()
        #expect(body["amount"] == nil)
    }

    @Test func hiddenCategoryNotOffered() throws {
        let model = try model(Self.accounts + Self.categories + [Fixtures.settings(hiddenCategoryIds: ["coffee"])])

        #expect(Set(model.categories.map(\.name)) == ["Food", "Taxi"])
    }

    @Test func hiddenParentHidesChildren() throws {
        let model = try model(Self.accounts + Self.categories + [
            Fixtures.category("pizza", name: "Pizza", parentId: "food"),
            Fixtures.settings(hiddenCategoryIds: ["food"]),
        ])

        #expect(Set(model.categories.map(\.name)) == ["Coffee", "Taxi"])
    }

    @Test func editingTransactionKeepsItsHiddenCategory() throws {
        let model = try model(Self.accounts + Self.categories + [
            Fixtures.transaction("tx-1", category: "food"),
            Fixtures.settings(hiddenCategoryIds: ["food", "coffee"]),
        ], editingId: "tx-1")

        #expect(Set(model.categories.map(\.name)) == ["Taxi", "Food"])
    }
}
