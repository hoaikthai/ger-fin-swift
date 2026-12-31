import Foundation
import Testing

@testable import GerFin

@MainActor
struct TransactionSheetModelTests {
    static let now = Fixtures.date("2026-10-20T10:30:00Z")

    static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }()

    static let rows: [any SyncDTO] = [
        Fixtures.account("acc-1", currency: "VND"),
        Fixtures.account("acc-2", currency: "VND"),
        Fixtures.category("food", name: "Food"),
        Fixtures.category("salary", name: "Salary", type: "income"),
        Fixtures.category("out", name: TransactionRepository.outgoingTransferCategory, type: "expense", isDefault: true),
        Fixtures.category("in", name: TransactionRepository.incomingTransferCategory, type: "income", isDefault: true),
    ]

    static let transferLegs: [any SyncDTO] = [
        Fixtures.transaction(
            "leg-out", amount: -100_000, account: "acc-1", category: "out", relatedId: "leg-in",
            description: "Move"),
        Fixtures.transaction(
            "leg-in", amount: 100_000, account: "acc-2", category: "in", relatedId: "leg-out",
            description: "Move"),
    ]

    let store: LocalStore
    let reader: LocalReader
    let repository: TransactionRepository

    init() throws {
        store = try Fixtures.store()
        reader = LocalReader(store: store)
        repository = TransactionRepository(store: store, writer: ChangeWriter(store: store))
    }

    private func model(_ route: TransactionSheetRoute, rows: [any SyncDTO] = rows) throws -> TransactionSheetModel {
        try Fixtures.seed(store, rows)
        let model = TransactionSheetModel(
            route: route, reader: reader, repository: repository,
            now: { Self.now }, calendar: Self.calendar)
        model.load()
        return model
    }

    @Test func newExpenseLoadsFormWithoutAlert() throws {
        let model = try model(.new(.expense))

        #expect(model.mode == .expense)
        #expect(model.form.isAvailable)
        #expect(model.showsSave)
        #expect(!model.isAlertShown)
        #expect(model.transferDetail == nil)
    }

    @Test func editOfMissingRowClosesAfterAlert() throws {
        let model = try model(.edit("missing"))

        #expect(model.isAlertShown)
        #expect(model.alertMessage == String(localized: "transactions.error.notFound"))
        #expect(!model.showsSave)
        #expect(model.dismissAlert())
        #expect(!model.isAlertShown)
        #expect(model.alertMessage == String(localized: "transactions.error.notFound"))
    }

    @Test func editOfIncomeSelectsIncomeMode() throws {
        let model = try model(
            .edit("tx-1"),
            rows: Self.rows + [
                Fixtures.transaction("tx-1", amount: 200_000, category: "salary")
            ])

        #expect(model.mode == .income)
        #expect(model.modes == [.expense, .income])
        #expect(model.form.type == .income)
    }

    @Test func transferLegRouteShowsTransferDetail() throws {
        let model = try model(.edit("leg-in"), rows: Self.rows + Self.transferLegs)

        let detail = try #require(model.transferDetail)
        #expect(detail.sourceId == "leg-out")
        #expect(detail.amount == 100_000)
        #expect(!model.showsSave)
        #expect(!model.isAlertShown)
    }

    @Test func transferLegWithMissingPartnerClosesAfterAlert() throws {
        let model = try model(.edit("leg-in"), rows: Self.rows + [Self.transferLegs[1]])

        #expect(model.transferDetail == nil)
        #expect(model.alertMessage == String(localized: "transactions.error.notFound"))
        #expect(model.dismissAlert())
    }

    @Test func deletingTransferRemovesBothLegs() throws {
        let model = try model(.edit("leg-in"), rows: Self.rows + Self.transferLegs)

        #expect(model.deleteTransfer())

        #expect(try reader.transaction(id: "leg-out") == nil)
        #expect(try reader.transaction(id: "leg-in") == nil)
        #expect(!model.isAlertShown)
    }

    @Test func saveOfRowDeletedMeanwhileShowsNotFoundAndCloses() throws {
        let model = try model(.edit("tx-1"), rows: Self.rows + [Fixtures.transaction("tx-1", category: "food")])
        model.form.description = "Dinner"
        try repository.delete("tx-1")

        #expect(!model.save())

        #expect(model.alertMessage == String(localized: "transactions.error.notFound"))
        #expect(model.isAlertShown)
        #expect(model.dismissAlert())
    }

    @Test func failedSaveOfNewTransferKeepsSheetOpen() throws {
        let model = try model(.new(.transfer), rows: Array(Self.rows.prefix(3)))
        model.transfer.toAccountId = "acc-2"
        model.transfer.amountText = "100"

        #expect(!model.save())

        #expect(model.alertMessage == String(localized: "transactions.error.transferUnavailable"))
        #expect(!model.dismissAlert())
    }

    @Test func savingNewExpenseSucceeds() throws {
        let model = try model(.new(.expense))
        model.form.amountText = "45000"
        model.form.categoryId = "food"

        #expect(model.canSave)
        #expect(model.save())
        #expect(!model.isAlertShown)
    }

    @Test func switchingModeSetsFormTypeAndLoadsTransfer() throws {
        let model = try model(.new(.expense))

        model.mode = .income
        #expect(model.form.type == .income)

        model.mode = .transfer
        #expect(model.transfer.isAvailable)
        #expect(model.transfer.fromAccountId == "acc-1")
    }

    @Test func newTransferKeepsFormLoadError() throws {
        try Fixtures.seed(store, Self.rows + [Fixtures.settings(baseCurrency: "VND")])
        let record = try #require(try store.records(.userSettings).first)
        record.replaceJSON(Data("{}".utf8))
        try store.save()
        let model = TransactionSheetModel(
            route: .new(.transfer), reader: reader, repository: repository,
            now: { Self.now }, calendar: Self.calendar)

        model.load()

        #expect(model.transfer.isAvailable)
        #expect(model.alertMessage == String(localized: "errors.unexpected"))
        #expect(model.isAlertShown)
        #expect(!model.dismissAlert())
    }

    @Test func newTransferSkipsUnreadableCategory() throws {
        try Fixtures.seed(store, Self.rows)
        let record = try #require(try store.record(.category, id: "food"))
        record.replaceJSON(Data("{}".utf8))
        try store.save()
        let model = TransactionSheetModel(
            route: .new(.transfer), reader: reader, repository: repository,
            now: { Self.now }, calendar: Self.calendar)

        model.load()

        #expect(model.transfer.errorMessage == nil)
        #expect(model.transfer.isAvailable)
        #expect(model.form.errorMessage == nil)
        #expect(!model.form.topCategories.contains { $0.id == "food" })
        #expect(!model.isAlertShown)
    }

    @Test func padKeysEditTheExpenseAmount() throws {
        let model = try model(.new(.expense))

        #expect(model.initialAmountTarget == .amount)
        #expect(model.isWholeOnly(for: .amount) == true)
        for key in [NumberPadKey.digit(4), .digit(5), .thousand] {
            model.apply(key, to: .amount)
        }

        #expect(model.form.amountText == "45000")
    }

    @Test func padKeysEditTheTransferAmounts() throws {
        let model = try model(
            .new(.transfer), rows: Self.rows + [Fixtures.account("acc-usd", currency: "USD")])
        model.transfer.toAccountId = "acc-usd"

        model.apply(.digit(7), to: .amount)
        model.apply(.digit(3), to: .received)
        model.apply(.decimal, to: .received)
        model.apply(.digit(5), to: .received)

        #expect(model.transfer.amountText == "7")
        #expect(model.transfer.receivedText == "3.5")
        #expect(model.isWholeOnly(for: .received) == false)
        #expect(model.form.amountText.isEmpty)
    }

    @Test func padKeysEditTheTransferFee() throws {
        let model = try model(
            .new(.transfer),
            rows: Self.rows + [
                Fixtures.category(
                    "fee", name: TransactionRepository.feeCategory, type: "expense", isDefault: true)
            ])
        #expect(model.isWholeOnly(for: .fee) == nil)

        model.transfer.hasFee = true
        #expect(model.isWholeOnly(for: .fee) == true)
        for key in [NumberPadKey.digit(5), .thousand, .decimal] {
            model.apply(key, to: .fee)
        }

        #expect(model.transfer.feeText == "5000")
        #expect(model.transfer.amountText.isEmpty)
    }

    @Test func padHasNoTargetForFeeOrWhenEditing() throws {
        let newModel = try model(.new(.expense))
        #expect(newModel.isWholeOnly(for: .fee) == nil)
        #expect(newModel.isWholeOnly(for: .received) == nil)

        let editModel = TransactionSheetModel(
            route: .edit("missing"), reader: reader, repository: repository,
            now: { Self.now }, calendar: Self.calendar)
        #expect(editModel.initialAmountTarget == nil)
    }

    @Test func linkedTransactionOffersOnlyItsOwnType() throws {
        let model = try model(
            .edit("t1"),
            rows: Self.rows + [
                Fixtures.account("acc-eur", currency: "EUR"),
                Fixtures.category("cat-repay", name: "Debt repayment"),
                Fixtures.person("p-1"),
                Fixtures.transaction("t1", amount: -30, account: "acc-eur", category: "cat-repay"),
                Fixtures.debtEntry("d1", kind: .repaid, amount: 30, currency: "EUR", transactionId: "t1"),
            ])

        #expect(model.modes == [.expense])
        #expect(model.form.debtPersonName == "Anna")
    }

    @Test func unlinkedEditKeepsBothTypes() throws {
        let model = try model(
            .edit("tx-1"), rows: Self.rows + [Fixtures.transaction("tx-1", amount: -5, category: "food")])

        #expect(model.modes == [.expense, .income])
    }
}
