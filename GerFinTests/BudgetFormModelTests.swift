import Foundation
import Testing

@testable import GerFin

@MainActor
struct BudgetFormModelTests {
    let store: LocalStore
    let repository: BudgetRepository
    let now = Fixtures.date("2026-12-22T10:00:00Z")

    init() throws {
        store = try Fixtures.store()
        var counter = 0
        repository = BudgetRepository(
            store: store, writer: ChangeWriter(store: store),
            makeId: {
                counter += 1
                return "id-\(counter)"
            })
    }

    private func calendar(offsetHours: Int) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: offsetHours * 3600) ?? .gmt
        return calendar
    }

    private func model(
        rows: [any SyncDTO] = [], editing: BudgetSeries? = nil, at date: Date? = nil,
        calendar: Calendar? = nil
    ) throws -> BudgetFormModel {
        try Fixtures.seed(store, rows + [Fixtures.settings()])
        return BudgetFormModel(
            reader: LocalReader(store: store), repository: repository, editing: editing,
            now: { date ?? now }, calendar: calendar ?? self.calendar(offsetHours: 7))
    }

    private func series(_ row: BudgetDTO, status: BudgetSeriesStatus = .current) -> BudgetSeries {
        BudgetSeries(latest: row, status: status)
    }

    private func decembers(_ id: String = "dec", categoryId: String? = nil, periodType: String = "monthly") -> BudgetDTO {
        Fixtures.budget(
            id, periodType: periodType, start: "2026-12-01T00:00:00Z", end: "2026-12-31T00:00:00Z",
            categoryId: categoryId)
    }

    private func payloads() throws -> [[String: JSONValue]] {
        try store.changes().map {
            guard case .object(let body) = try $0.payloadValue() else { return [:] }
            return body
        }
    }

    @Test func newDefaults() throws {
        let model = try model()

        #expect(model.periodType == .monthly)
        #expect(model.categoryId == nil)
        #expect(model.isRepeating)
        #expect(!model.rollover)
        #expect(model.currency == "VND")
        #expect(!model.isEditing)
        #expect(!model.isReadOnly)
        #expect(model.showsRepeat)
        #expect(!model.canSave)
    }

    @Test func targetsAreExpenseCategoriesSorted() throws {
        let model = try model(rows: [
            Fixtures.category("b", name: "Bills"),
            Fixtures.category("a", name: "Auto"),
            Fixtures.category("i", name: "Salary", type: "income"),
            Fixtures.category("h", name: "Hidden"),
            Fixtures.settings(hiddenCategoryIds: ["h"]),
        ])

        #expect(model.targets.map(\.id) == ["a", "b", "h"])
    }

    @Test func createsMonthlyCategoryBudget() throws {
        let model = try model(rows: [Fixtures.category("c")])
        model.categoryId = "c"
        model.amountText = "2000000"
        model.rollover = true

        #expect(model.canSave)
        #expect(model.save())

        let row = try #require(try store.record(.budget, id: "id-1")).decoded(BudgetDTO.self)
        #expect(row.categoryId == "c")
        #expect(row.periodType == "monthly")
        #expect(row.amount == 2_000_000)
        #expect(row.currency == "VND")
        #expect(row.rollover && row.isRepeating)
        #expect(row.periodStart == BudgetPeriod.utcDate(year: 2026, month: 12, day: 1))
        let body = try #require(try payloads().first)
        #expect(body["categoryId"] == .string("c"))
        #expect(body["rollover"] == .bool(true))
    }

    @Test func createsCustom() throws {
        let local = calendar(offsetHours: 7)
        let model = try model(calendar: local)
        model.periodType = .custom
        model.amountText = "500000"
        model.endDate = local.date(from: DateComponents(year: 2027, month: 1, day: 10)) ?? now

        #expect(!model.showsRepeat)
        #expect(!model.showsRollover)
        #expect(model.save())

        let row = try #require(try store.record(.budget, id: "id-1")).decoded(BudgetDTO.self)
        #expect(row.periodEnd == BudgetPeriod.utcDate(year: 2027, month: 1, day: 10))
        #expect(!row.isRepeating)
        #expect(!row.rollover)
    }

    @Test func minimumEndDateIsUtcToday() throws {
        let local = calendar(offsetHours: -10)
        let model = try model(at: Fixtures.date("2026-12-22T05:00:00Z"), calendar: local)

        #expect(model.minimumEndDate == local.date(from: DateComponents(year: 2026, month: 12, day: 22)))
        #expect(model.endDate == model.minimumEndDate)
    }

    @Test func rejectsZeroAmount() throws {
        let model = try model()
        model.amountText = "0"

        #expect(model.validationMessage == String(localized: "validation.budget.amount"))
        #expect(!model.canSave)
        #expect(!model.save())
        #expect(try store.changes().isEmpty)
    }

    @Test func rejectsAmountAboveTheLimit() throws {
        let model = try model()
        model.amountText = "10000000000000"

        #expect(model.validationMessage == String(localized: "validation.amount.tooLarge"))
        #expect(!model.canSave)
        #expect(!model.save())
        #expect(try store.changes().isEmpty)
    }

    @Test func refusesDuplicateInSamePeriod() throws {
        let model = try model(rows: [decembers()])
        model.amountText = "100"

        #expect(model.validationMessage == String(localized: "budgets.form.duplicate"))
        #expect(!model.save())
        #expect(try store.changes().isEmpty)
    }

    @Test func duplicateIgnoresEndedOtherPeriod() throws {
        let october = Fixtures.budget("oct")
        let model = try model(rows: [october])
        model.amountText = "100"

        #expect(model.validationMessage == nil)
        #expect(model.save())
    }

    @Test func duplicateIgnoresOtherCategory() throws {
        let model = try model(rows: [decembers(categoryId: "c")])
        model.amountText = "100"

        #expect(model.validationMessage == nil)
    }

    @Test func editLoadsValues() throws {
        var row = decembers("dec", categoryId: "c")
        row.rollover = true
        let model = try model(rows: [Fixtures.category("c")], editing: series(row))

        #expect(model.isEditing)
        #expect(!model.isReadOnly)
        #expect(model.categoryId == "c")
        #expect(model.periodType == .monthly)
        #expect(model.amountText == "5000000")
        #expect(model.isRepeating)
        #expect(model.rollover)
        #expect(model.currency == "VND")
        #expect(model.validationMessage == nil)
        #expect(!model.canSave)
    }

    @Test func editSendsOnlyChanged() throws {
        let row = decembers()
        let model = try model(rows: [row], editing: series(row))
        model.amountText = "6000000"

        #expect(model.canSave)
        #expect(model.save())

        let body = try #require(try payloads().first)
        #expect(body["amount"] == .number(6_000_000))
        #expect(body["rollover"] == nil)
        #expect(body["isRepeating"] == nil)
    }

    @Test func repeatOffTurnsRolloverOff() throws {
        var row = decembers()
        row.rollover = true
        let model = try model(rows: [row], editing: series(row))

        model.isRepeating = false

        #expect(!model.rollover)
        #expect(!model.showsRollover)
        #expect(model.save())
        let body = try #require(try payloads().first)
        #expect(body["isRepeating"] == .bool(false))
        #expect(body["rollover"] == .bool(false))
    }

    @Test func editCustomIgnoresRepeatAndRollover() throws {
        let row = Fixtures.budget(
            "cus", periodType: "custom", start: "2026-12-20T00:00:00Z",
            end: "2027-01-10T00:00:00Z", isRepeating: false)
        let model = try model(rows: [row], editing: series(row))

        #expect(!model.showsRepeat)
        #expect(!model.showsRollover)
        model.amountText = "1"
        #expect(model.save())
        let body = try #require(try payloads().first)
        #expect(body["isRepeating"] == nil)
    }

    @Test func editCustomShowsEndDate() throws {
        let row = Fixtures.budget(
            "cus", periodType: "custom", start: "2026-12-20T00:00:00Z",
            end: "2027-01-10T00:00:00Z", isRepeating: false)
        let model = try model(rows: [row], editing: series(row))

        #expect(model.editingEndDate == row.periodEnd)
    }

    @Test func editMonthlyHasNoEndDate() throws {
        let row = decembers()
        let model = try model(rows: [row], editing: series(row))

        #expect(model.editingEndDate == nil)
        #expect(try self.model().editingEndDate == nil)
    }

    @Test func endedIsReadOnly() throws {
        let row = Fixtures.budget("oct")
        let model = try model(rows: [row], editing: series(row, status: .ended))
        model.amountText = "1"

        #expect(model.isReadOnly)
        #expect(!model.canSave)
        #expect(!model.save())
        #expect(try store.changes().isEmpty)
    }

    @Test func deleteRemovesSeries() throws {
        let first = Fixtures.budget("a", seriesId: "s")
        let second = Fixtures.budget("b", start: "2026-11-01T00:00:00Z", end: "2026-11-30T00:00:00Z", seriesId: "s")
        let model = try model(rows: [first, second], editing: series(second))

        #expect(model.delete())
        #expect(try LocalReader(store: store).all(BudgetDTO.self).isEmpty)
    }

    @Test func numberPadKeysEditTheAmount() throws {
        let model = try model()
        for key in [NumberPadKey.digit(1), .thousand, .thousand] { model.apply(key) }
        #expect(model.amountText == "1000000")
        model.apply(.delete)

        #expect(model.amountText == "100000")
        #expect(model.isWholeOnly)
    }
}
