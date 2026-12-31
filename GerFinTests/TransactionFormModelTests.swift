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
    let recurring: RecurringRepository

    init() throws {
        store = try Fixtures.store()
        let writer = ChangeWriter(store: store)
        repository = TransactionRepository(store: store, writer: writer)
        recurring = RecurringRepository(store: store, writer: writer)
    }

    private func repeatModel(_ rows: [any SyncDTO], editingId: String? = nil) throws -> TransactionFormModel {
        try Fixtures.seed(store, rows)
        let model = TransactionFormModel(
            reader: LocalReader(store: store), repository: repository,
            recurring: recurring, editingId: editingId, now: { Self.now },
            calendar: Self.calendar)
        model.load()
        return model
    }

    private func model(
        _ rows: [any SyncDTO], editingId: String? = nil,
        type: TransactionType = .expense
    ) throws -> TransactionFormModel {
        try Fixtures.seed(store, rows)
        let model = TransactionFormModel(
            reader: LocalReader(store: store), repository: repository,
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
        let model = TransactionFormModel(
            reader: LocalReader(store: store),
            repository: TransactionRepository(store: store, writer: ChangeWriter(store: store)),
            now: { now }, calendar: calendar)
        model.load()
        return model.accountId
    }

    @Test func defaultsToSettingsAccountThenLatestThenFirst() throws {
        #expect(try Self.defaultAccount(Self.accounts + [Fixtures.settings(defaultAccountId: "acc-2")]) == "acc-2")
        #expect(
            try Self.defaultAccount(
                Self.accounts + [
                    Fixtures.account("acc-3"),
                    Fixtures.account("acc-4", isActive: false),
                    Fixtures.settings(defaultAccountId: "acc-4"),
                    Fixtures.transaction("old", account: "acc-1", date: "2026-10-01T09:00:00Z"),
                    Fixtures.transaction("new", account: "acc-3", date: "2026-10-10T09:00:00Z"),
                ]) == "acc-3")
        #expect(
            try Self.defaultAccount([
                Fixtures.account("acc-2"),
                Fixtures.account("acc-0", isActive: false),
                Fixtures.account("acc-1"),
            ]) == "acc-1")
    }

    @Test func defaultAccountFallsBackToFirstByNameNotMostUsed() throws {
        #expect(
            try Self.defaultAccount([
                Fixtures.account("acc-0", isActive: false),
                Fixtures.account("acc-1"),
                Fixtures.account("acc-2"),
                Fixtures.transaction("a", account: "acc-2", date: "2026-10-10T09:00:00Z"),
                Fixtures.transaction("b", account: "acc-2", date: "2026-10-11T09:00:00Z"),
                Fixtures.transaction("c", account: "acc-2", date: "2026-10-12T09:00:00Z"),
                Fixtures.transaction("d", account: "acc-1", date: "2026-10-13T09:00:00Z"),
                Fixtures.transaction("e", account: "acc-0", date: "2026-10-14T09:00:00Z"),
            ]) == "acc-1")
    }

    @Test func gridHasTypeCategoriesWithoutTransfersOrderedByRecentUse() throws {
        let model = try model(
            Self.accounts + Self.categories + [
                Fixtures.transaction("c1", category: "coffee", date: "2026-10-10T09:00:00Z"),
                Fixtures.transaction("c2", category: "coffee", date: "2026-10-11T09:00:00Z"),
                Fixtures.transaction("t1", category: "taxi", date: "2026-10-05T09:00:00Z"),
                Fixtures.transaction("f1", category: "food", date: "2026-10-01T09:00:00Z"),
                Fixtures.transaction("f2", category: "food", date: "2026-10-02T09:00:00Z"),
                Fixtures.transaction("f3", category: "food", date: "2026-10-03T09:00:00Z"),
            ])

        #expect(model.topCategories.map(\.name) == ["Food", "Coffee", "Taxi"])
        #expect(model.topCategories.first?.icon == EmojiIcon.categoryFallback)
    }

    @Test func accountsAreOrderedByUseInThirtyDays() throws {
        let model = try model(
            [Fixtures.account("acc-1"), Fixtures.account("acc-2"), Fixtures.account("acc-3"), Fixtures.account("acc-4")]
                + Self.categories + [
                    Fixtures.transaction("a", account: "acc-3", category: "food", date: "2026-10-10T09:00:00Z"),
                    Fixtures.transaction("b", account: "acc-3", category: "food", date: "2026-10-11T09:00:00Z"),
                    Fixtures.transaction("c", account: "acc-3", category: "food", date: "2026-10-12T09:00:00Z"),
                    Fixtures.transaction("d", account: "acc-2", category: "food", date: "2026-10-12T09:00:00Z"),
                    Fixtures.transaction("e", account: "acc-4", category: "food", date: "2026-09-19T09:00:00Z"),
                    Fixtures.transaction("f", account: "acc-4", category: "food", date: "2026-09-18T09:00:00Z"),
                ])

        #expect(model.accounts.map(\.id) == ["acc-3", "acc-2", "acc-1", "acc-4"])
        #expect(model.accountUses == ["acc-3": 3, "acc-2": 1])
    }

    @Test func usageWindowIsThirtyDays() throws {
        let model = try model(
            Self.accounts + Self.categories + [
                Fixtures.transaction("t1", category: "taxi", date: "2026-09-10T09:00:00Z"),
                Fixtures.transaction("c1", category: "coffee", date: "2026-10-19T09:00:00Z"),
            ])

        let ids = model.topCategories.map(\.id)

        #expect(ids.first == "coffee")
        if let taxi = ids.firstIndex(of: "taxi") {
            #expect(taxi > 0)
            #expect(model.topCategories[taxi].uses == 0)
        }
    }

    @Test func topCategoriesFollowTheSelectedAccount() throws {
        let model = try model(
            Self.accounts + Self.categories + [
                Fixtures.transaction("f1", account: "acc-1", category: "food", date: "2026-10-10T09:00:00Z"),
                Fixtures.transaction("f2", account: "acc-1", category: "food", date: "2026-10-11T09:00:00Z"),
                Fixtures.transaction("f3", account: "acc-1", category: "food", date: "2026-10-12T09:00:00Z"),
                Fixtures.transaction("t1", account: "acc-2", category: "taxi", date: "2026-10-10T09:00:00Z"),
                Fixtures.transaction("t2", account: "acc-2", category: "taxi", date: "2026-10-11T09:00:00Z"),
                Fixtures.transaction("t3", account: "acc-2", category: "taxi", date: "2026-10-12T09:00:00Z"),
            ])
        model.accountId = "acc-1"
        model.categoryId = "coffee"

        #expect(model.topCategories.first?.id == "food")

        model.accountId = "acc-2"

        #expect(model.topCategories.first?.id == "taxi")
        #expect(model.categoryId == "coffee")
    }

    @Test func categoryGroupsListEveryCandidate() throws {
        let model = try model(
            Self.accounts + Self.categories + [Fixtures.category("pizza", name: "Pizza", parentId: "food")])

        #expect(model.categoryGroups.map(\.id) == ["coffee", "food", "taxi"])
        #expect(model.categoryGroups.first { $0.id == "food" }?.children.map(\.id) == ["pizza"])
    }

    @Test func switchingTypeClearsCategoryAndShowsIncomeCategories() throws {
        let model = try model(Self.accounts + Self.categories)
        model.categoryId = "food"

        model.type = .income

        #expect(model.categoryId == nil)
        #expect(model.topCategories.map(\.name) == ["Salary"])
    }

    @Test func rejectsTooLongDescription() throws {
        let model = try model(Self.accounts + Self.categories)
        model.categoryId = "food"
        model.amountText = "1"
        model.description = String(repeating: "a", count: 256)
        #expect(model.descriptionError == "Description must be 255 characters or fewer")
        #expect(!model.canSave)
        model.description = String(repeating: "a", count: 255)
        #expect(model.descriptionError == nil)
        #expect(model.canSave)
    }

    @Test func saveDisabledForZeroAmount() throws {
        let model = try model(Self.accounts + Self.categories)
        model.categoryId = "food"
        model.amountText = "0"
        #expect(!model.canSave)

        model.amountText = "1"
        #expect(model.canSave)
    }

    @Test func saveDisabledForAmountAboveTheLimit() throws {
        let model = try model(Self.accounts + Self.categories)
        model.categoryId = "food"
        model.amountText = "10000000000000"
        #expect(!model.canSave)

        model.amountText = "9999999999999"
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
        let model = try model(
            Self.accounts + Self.categories + [Fixtures.transaction("tx-1", category: "food")],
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
        let model = try model(
            Self.accounts + Self.categories + [Fixtures.transaction("tx-1", category: "food")],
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
        let model = try model(
            Self.accounts + Self.categories + [Fixtures.transaction("tx-1", category: "food")],
            editingId: "tx-1")
        #expect(!model.canSave)
    }

    @Test func pickingSameDayIsNotAChange() throws {
        let model = try model(
            Self.accounts + Self.categories + [Fixtures.transaction("tx-1", category: "food")],
            editingId: "tx-1")
        model.date = Fixtures.date("2026-10-05T00:00:00Z")
        #expect(!model.canSave)
    }

    @Test func editKeepsInactiveCurrentAccount() throws {
        let model = try model(
            [Fixtures.account("acc-1", isActive: false), Fixtures.account("acc-2")]
                + Self.categories + [Fixtures.transaction("tx-1", category: "food")],
            editingId: "tx-1")

        #expect(model.isAvailable)
        #expect(model.accounts.map(\.id) == ["acc-1", "acc-2"])
        #expect(model.accountId == "acc-1")
    }

    @Test func editKeepsCategoryMissingFromGrid() throws {
        let model = try model(
            Self.accounts + Self.categories + [Fixtures.transaction("tx-1", category: "out")],
            editingId: "tx-1")

        #expect(model.topCategories.map(\.id).contains("out"))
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
        let model = try model(
            Self.accounts + Self.categories + [Fixtures.transaction("tx-1", category: "food")],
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
        let model = try model(
            Self.accounts + Self.categories + [Fixtures.transaction("tx-1", category: "food")],
            editingId: "tx-1")

        #expect(model.delete())

        #expect(try LocalReader(store: store).transaction(id: "tx-1") == nil)
    }

    @Test func cannotSaveEmptyDescriptionWithoutLocalCategory() throws {
        let model = try model(
            Self.accounts + Self.categories + [Fixtures.transaction("tx-1", category: "ghost")],
            editingId: "tx-1")
        model.description = "  "
        #expect(!model.canSave)
        #expect(!model.save())
        #expect(try store.changes().isEmpty)
    }

    @Test func editOfHighPrecisionAmountIsNotAChange() throws {
        let model = try model(
            Self.accounts + Self.categories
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

        #expect(Set(model.topCategories.map(\.name)) == ["Food", "Taxi"])
    }

    @Test func hiddenParentHidesChildren() throws {
        let model = try model(
            Self.accounts + Self.categories + [
                Fixtures.category("pizza", name: "Pizza", parentId: "food"),
                Fixtures.settings(hiddenCategoryIds: ["food"]),
            ])

        #expect(Set(model.topCategories.map(\.name)) == ["Coffee", "Taxi"])
    }

    @Test func editingTransactionKeepsItsHiddenCategory() throws {
        let model = try model(
            Self.accounts + Self.categories + [
                Fixtures.transaction("tx-1", category: "food"),
                Fixtures.settings(hiddenCategoryIds: ["food", "coffee"]),
            ], editingId: "tx-1")

        #expect(Set(model.topCategories.map(\.name)) == ["Taxi", "Food"])
    }

    @Test func newExcludedTransactionSavesFlag() throws {
        let model = try model(Self.accounts + Self.categories)
        #expect(!model.isExcludedFromReports)
        model.amountText = "45000"
        model.categoryId = "coffee"
        model.isExcludedFromReports = true

        #expect(model.save())

        #expect(try payload()["isExcludedFromReports"] == .bool(true))
    }

    @Test func editLoadsAndChangesExcludedFlag() throws {
        var row = Fixtures.transaction("tx-1", category: "food")
        row.isExcludedFromReports = true
        let model = try model(Self.accounts + Self.categories + [row], editingId: "tx-1")

        #expect(model.isExcludedFromReports)
        #expect(!model.canSave)

        model.isExcludedFromReports = false
        #expect(model.canSave)
        #expect(model.save())

        let body = try payload()
        #expect(Set(body.keys) == ["isExcludedFromReports", "clientModifiedAt"])
        #expect(body["isExcludedFromReports"] == .bool(false))
    }

    @Test func editWithoutFlagChangeDoesNotSendIt() throws {
        let model = try model(
            Self.accounts + Self.categories + [Fixtures.transaction("tx-1", category: "food")],
            editingId: "tx-1")
        model.description = "Dinner"

        #expect(model.save())

        #expect(try payload()["isExcludedFromReports"] == nil)
    }

    @Test func repeatingExcludedTransactionFlagsTemplateToo() throws {
        let model = try repeatModel(Self.accounts + Self.categories)
        model.amountText = "45000"
        model.categoryId = "coffee"
        model.repeatFrequency = .monthly
        model.isExcludedFromReports = true

        #expect(model.save())

        let changes = try store.changes()
        #expect(changes.count == 2)
        guard case .object(let template) = try changes[0].payloadValue(),
            case .object(let transaction) = try changes[1].payloadValue()
        else {
            Issue.record("payload is not an object")
            return
        }
        #expect(template["isExcludedFromReports"] == .bool(true))
        #expect(transaction["isExcludedFromReports"] == .bool(true))
    }

    @Test func repeatSaveCreatesTemplateThenLinkedTransaction() throws {
        let model = try repeatModel(Self.accounts + Self.categories)
        model.amountText = "45000"
        model.categoryId = "coffee"
        model.repeatFrequency = .monthly

        #expect(model.nextDueDate == Fixtures.date("2026-11-20T12:00:00Z"))
        #expect(model.save())

        let changes = try store.changes()
        #expect(changes.count == 2)
        #expect(changes[0].changeTarget == .recurringTransaction)
        #expect(changes[1].changeTarget == .transaction)
        guard case .object(let template) = try changes[0].payloadValue(),
            case .object(let transaction) = try changes[1].payloadValue()
        else {
            Issue.record("payload is not an object")
            return
        }
        #expect(template["amount"] == .number(45_000))
        #expect(template["frequency"] == .string("monthly"))
        #expect(template["startDate"] == .date(Fixtures.date("2026-10-20T12:00:00Z")))
        #expect(template["nextDueDate"] == .date(Fixtures.date("2026-11-20T12:00:00Z")))
        #expect(transaction["amount"] == .number(-45_000))
        #expect(transaction["recurringTransactionId"] == template["id"])
    }

    @Test func repeatNeverCreatesNoTemplate() throws {
        let model = try repeatModel(Self.accounts + Self.categories)
        model.amountText = "45000"
        model.categoryId = "coffee"
        model.endDate = Fixtures.date("2027-01-01T12:00:00Z")

        #expect(model.save())

        let changes = try store.changes()
        #expect(changes.count == 1)
        #expect(changes[0].changeTarget == .transaction)
        #expect(model.nextDueDate == nil)
    }

    @Test func endDateBeforeNextDueBlocksSave() throws {
        let model = try repeatModel(Self.accounts + Self.categories)
        model.amountText = "45000"
        model.categoryId = "coffee"
        model.repeatFrequency = .monthly
        model.endDate = Fixtures.date("2026-11-19T12:00:00Z")

        #expect(!model.canSave)
        #expect(model.repeatError == String(localized: "validation.recurring.endBeforeNext"))

        model.endDate = Fixtures.date("2026-11-20T08:00:00Z")

        #expect(model.canSave)
        #expect(model.repeatError == nil)
        #expect(model.save())
        guard case .object(let template) = try store.changes()[0].payloadValue() else {
            Issue.record("payload is not an object")
            return
        }
        #expect(template["endDate"] == .date(Fixtures.date("2026-11-20T12:00:00Z")))
    }

    @Test func repeatHiddenWhenEditing() throws {
        let model = try repeatModel(
            Self.accounts + Self.categories + [Fixtures.transaction("tx-1", category: "food")],
            editingId: "tx-1")
        model.repeatFrequency = .weekly
        model.description = "Changed"

        #expect(!model.showsRepeat)
        #expect(model.save())
        #expect(try store.changes().allSatisfy { $0.changeTarget == .transaction })
    }

    @Test func showsRepeatOnlyWithRepository() throws {
        #expect(try repeatModel(Self.accounts + Self.categories).showsRepeat)
        #expect(try !model(Self.accounts + Self.categories).showsRepeat)
    }

    @Test func typeChangeKeepsRepeat() throws {
        let model = try repeatModel(Self.accounts + Self.categories)
        model.repeatFrequency = .weekly

        model.type = .income

        #expect(model.repeatFrequency == .weekly)
    }

    @Test func createSendsSelectedEvent() throws {
        let model = try repeatModel(
            Self.accounts + Self.categories + [Fixtures.event("ev-1", name: "Trip")])
        model.categoryId = "food"
        model.amountText = "50000"
        model.selectedEventId = "ev-1"
        #expect(model.save())
        let body = try #require(try store.changes().last).payloadValue()
        #expect(body["eventId"] == .string("ev-1"))
    }

    @Test func createWithoutEventOmitsIt() throws {
        let model = try repeatModel(Self.accounts + Self.categories)
        model.categoryId = "food"
        model.amountText = "50000"
        #expect(model.save())
        let body = try #require(try store.changes().last).payloadValue()
        #expect(body["eventId"] == nil)
    }

    @Test func editLoadsLinkedEvent() throws {
        let model = try repeatModel(
            Self.accounts + Self.categories + [
                Fixtures.event("ev-1", name: "Trip"),
                Fixtures.transaction("tx-1", account: "acc-1", category: "food", eventId: "ev-1"),
            ], editingId: "tx-1")
        #expect(model.selectedEventId == "ev-1")
        #expect(!model.canSave)
    }

    @Test func deletedEventLoadsAsNone() throws {
        let model = try repeatModel(
            Self.accounts + Self.categories + [
                Fixtures.transaction("tx-1", account: "acc-1", category: "food", eventId: "gone")
            ], editingId: "tx-1")
        #expect(model.selectedEventId == nil)
        #expect(!model.canSave)
    }

    @Test func changingEventSendsSetAndClear() throws {
        let model = try repeatModel(
            Self.accounts + Self.categories + [
                Fixtures.event("ev-1", name: "Trip"),
                Fixtures.transaction("tx-1", account: "acc-1", category: "food"),
            ], editingId: "tx-1")
        model.selectedEventId = "ev-1"
        #expect(model.canSave)
        #expect(model.save())
        let set = try #require(try store.changes().last).payloadValue()
        #expect(set["eventId"] == .string("ev-1"))
        #expect(set["clearEventId"] == .bool(false))

        let reloaded = try repeatModel([], editingId: "tx-1")
        reloaded.selectedEventId = nil
        #expect(reloaded.save())
        let cleared = try #require(try store.changes().last).payloadValue()
        #expect(cleared["clearEventId"] == .bool(true))
    }

    @Test func eventOptionsListActiveEventsOnly() throws {
        let model = try repeatModel(
            Self.accounts + Self.categories + [
                Fixtures.event("a", name: "A", isArchived: true), Fixtures.event("b", name: "B"),
            ])
        #expect(model.eventOptions.map(\.id) == ["b"])
    }

    private static let repaymentRows: [any SyncDTO] = [
        Fixtures.account("acc-eur", currency: "EUR"),
        Fixtures.category("cat-repay", name: "Debt repayment"),
        Fixtures.person("p-1", name: "Anna"),
        Fixtures.debtEntry("d0", kind: .borrowed, amount: 40, currency: "EUR"),
        Fixtures.transaction("t1", amount: -30, account: "acc-eur", category: "cat-repay"),
        Fixtures.debtEntry("d1", kind: .repaid, amount: 30, currency: "EUR", transactionId: "t1"),
    ]

    @Test func linkedTransactionLoadsThePersonName() throws {
        let model = try model(Self.repaymentRows, editingId: "t1")

        #expect(model.isDebtLinked)
        #expect(model.debtPersonName == "Anna")
    }

    @Test func linkedTransactionWithoutAPersonStaysLocked() throws {
        let model = try model(
            Self.repaymentRows.filter { ($0 as? PersonDTO) == nil }, editingId: "t1")

        #expect(model.isDebtLinked)
        #expect(model.debtPersonName == nil)
    }

    @Test func reloadClearsTheLinkWhenTheEntryIsGone() throws {
        let model = try model(Self.repaymentRows, editingId: "t1")
        try ChangeWriter(store: store).delete(.debtEntry, id: "d1")

        model.load()

        #expect(!model.isDebtLinked)
        #expect(model.debtPersonName == nil)
    }

    @Test func linkedTransactionCannotBeIncludedInReports() throws {
        var excluded = Fixtures.transaction("t1", amount: -30, account: "acc-eur", category: "cat-repay")
        excluded.isExcludedFromReports = true
        let model = try model(
            Self.repaymentRows.filter { ($0 as? TransactionDTO) == nil } + [excluded], editingId: "t1")
        model.isExcludedFromReports = false

        #expect(!model.save())
        #expect(model.errorMessage == String(localized: "debts.error.lockedField"))
    }

    @Test(
        arguments: [
            (DebtError.notFound, "errors.notFound"),
            (.missingDebtCategory, "debts.error.missingDebtCategory"),
            (.nothingOwed, "debts.error.nothingOwed"),
            (.currencyMismatch, "debts.error.currencyMismatch"),
            (.lockedField, "debts.error.lockedField"),
        ])
    func debtErrorsHaveTheirOwnMessage(error: DebtError, key: String) {
        let message = TransactionFormModel.message(for: error)

        #expect(message == String(localized: String.LocalizationValue(key)))
        #expect(message != key)
        #expect(message != String(localized: "errors.unexpected"))
    }

    @Test func unlinkedTransactionHasNoPersonName() throws {
        let model = try model(
            Self.categories + Self.accounts + [Fixtures.transaction("t1", amount: -10, account: "acc-1", category: "food")],
            editingId: "t1")

        #expect(!model.isDebtLinked)
        #expect(model.debtPersonName == nil)
    }

    @Test func overBalanceRepaymentFailsWithTheOwedAmount() throws {
        let model = try model(Self.repaymentRows, editingId: "t1")
        model.amountText = "45"

        #expect(!model.save())
        #expect(
            model.errorMessage
                == String(localized: "debts.error.exceedsBalance \(Formatters.currency(40, code: "EUR"))"))
    }

    @Test func repaymentWithinTheOpenBalanceSaves() throws {
        let model = try model(Self.repaymentRows, editingId: "t1")
        model.amountText = "40"

        #expect(model.save())
    }

    private func ruleModel(description: String, category: String = "coffee", relatedId: String? = nil) throws -> TransactionFormModel {
        try model(
            Self.accounts + Self.categories + [
                Fixtures.transaction("t1", category: category, relatedId: relatedId, description: description)
            ], editingId: "t1")
    }

    @Test func canMakeRuleWhenEditingAnExpense() throws {
        #expect(try ruleModel(description: "Highlands").canMakeRule)
    }

    @Test func cannotMakeRuleForANewTransaction() throws {
        #expect(try !model(Self.accounts + Self.categories).canMakeRule)
    }

    @Test func cannotMakeRuleForADebtLinkedTransaction() throws {
        #expect(try !model(Self.repaymentRows, editingId: "t1").canMakeRule)
    }

    @Test func cannotMakeRuleForATransferLeg() throws {
        #expect(try !ruleModel(description: "Highlands", relatedId: "t2").canMakeRule)
    }

    @Test func rulePrefillUsesTheTrimmedDescriptionAndCurrentCategory() throws {
        let model = try ruleModel(description: "  Highlands  ")
        model.categoryId = "taxi"

        #expect(model.rulePrefill.keyword == "Highlands")
        #expect(model.rulePrefill.categoryId == "taxi")
    }

    @Test func rulePrefillCutsLongDescriptionsAtOneHundredScalars() throws {
        let ascii = try ruleModel(description: String(repeating: "a", count: 150))
        #expect(ascii.rulePrefill.keyword == String(repeating: "a", count: 100))

        let accented = try ruleModel(description: String(repeating: "e\u{0301}", count: 80))
        #expect(accented.rulePrefill.keyword.count == 50)
        #expect(accented.rulePrefill.keyword.unicodeScalars.count == 100)
    }

    @Test func rulePrefillIsEmptyForABlankDescription() throws {
        #expect(try ruleModel(description: "   ").rulePrefill.keyword.isEmpty)
    }
}
