import Foundation
import Testing

@testable import GerFin

@MainActor
struct RecurringFormModelTests {
    let store: LocalStore
    let repository: RecurringRepository
    let now = Fixtures.date("2026-12-23T09:00:00Z")
    let calendar: Calendar

    init() throws {
        store = try Fixtures.store()
        repository = RecurringRepository(store: store, writer: ChangeWriter(store: store))
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 7 * 3600) ?? .gmt
        self.calendar = calendar
    }

    private func template(
        type: TransactionType = .expense, amount: Decimal = 500, account: String = "acc-1",
        category: String = "cat-1", frequency: String = "monthly", start: String = "2026-11-23T12:00:00Z",
        next: String? = "2026-12-23T12:00:00Z", end: String? = nil,
        active: Bool = true
    ) -> RecurringTransactionDTO {
        RecurringTransactionDTO(
            id: "rec-1", type: type, amount: amount, description: "Rent", categoryId: category,
            accountId: account, frequency: frequency, startDate: Fixtures.date(start),
            endDate: end.map(Fixtures.date), nextDueDate: next.map(Fixtures.date), isActive: active)
    }

    private func model(
        _ template: RecurringTransactionDTO? = nil, extra: [any SyncDTO] = [],
        settings: UserSettingsDTO? = nil, now: Date? = nil
    ) throws -> RecurringFormModel {
        let now = now ?? self.now
        try Fixtures.seed(
            store,
            [
                template ?? self.template(), settings ?? Fixtures.settings(), Fixtures.account("acc-1", currency: "USD"),
                Fixtures.category("cat-1", name: "Rent"), Fixtures.category("cat-2", name: "Bills"),
            ] + extra)
        let model = RecurringFormModel(
            reader: LocalReader(store: store), repository: repository, editingId: "rec-1",
            now: { now }, calendar: calendar)
        model.load()
        return model
    }

    private func payloads() throws -> [[String: JSONValue]] {
        try store.changes().map {
            guard case .object(let body) = try $0.payloadValue() else { return [:] }
            return body
        }
    }

    private func stored() throws -> RecurringTransactionDTO {
        try #require(try store.record(.recurringTransaction, id: "rec-1")).decoded(RecurringTransactionDTO.self)
    }

    @Test func loadsTemplateFields() throws {
        let model = try model(template(end: "2026-12-31T12:00:00Z"))

        #expect(model.amountText == "500")
        #expect(model.description == "Rent")
        #expect(model.categoryId == "cat-1")
        #expect(model.accountId == "acc-1")
        #expect(model.frequency == .monthly)
        #expect(model.isActive)
        #expect(model.startDate == Fixtures.date("2026-11-23T12:00:00Z"))
        #expect(model.endDate.map { calendar.component(.day, from: $0) } == 31)
        #expect(model.errorMessage == nil)
    }

    @Test func categoriesMatchTypeExcludingTransferAndHidden() throws {
        let model = try model(
            extra: [
                Fixtures.category("cat-3", name: "Salary", type: "income"),
                Fixtures.category("cat-4", name: "Hidden"),
                Fixtures.category("cat-5", name: "Child", parentId: "cat-4"),
                Fixtures.category("cat-6", name: TransactionRepository.outgoingTransferCategory, isDefault: true),
            ], settings: Fixtures.settings(hiddenCategoryIds: ["cat-4"]))

        #expect(Set(model.categories.map(\.id)) == ["cat-1", "cat-2"])
    }

    @Test func categoriesLeaveOutDebtDefaults() throws {
        let model = try model(
            extra: [
                Fixtures.category("cat-7", name: "Loan", isDefault: true),
                Fixtures.category("cat-8", name: "Loan", userId: "user-1"),
            ])

        #expect(Set(model.categories.map(\.id)) == ["cat-1", "cat-2", "cat-8"])
    }

    @Test func currentCategoryStaysWhenHidden() throws {
        let model = try model(settings: Fixtures.settings(hiddenCategoryIds: ["cat-1"]))

        #expect(Set(model.categories.map(\.id)) == ["cat-1", "cat-2"])
    }

    @Test func accountsAreActivePlusCurrent() throws {
        let model = try model(
            template(account: "acc-old"),
            extra: [
                Fixtures.account("acc-old", isActive: false),
                Fixtures.account("acc-off", isActive: false),
                Fixtures.account("acc-on"),
            ])

        #expect(Set(model.accounts.map(\.id)) == ["acc-1", "acc-old", "acc-on"])
    }

    @Test func canSaveNeedsChangeAndValidAmount() throws {
        let model = try model()
        #expect(!model.canSave)

        model.amountText = ""
        #expect(!model.canSave)
        model.amountText = "0"
        #expect(!model.canSave)
        model.amountText = "600"
        #expect(model.canSave)
        model.amountText = "500"
        #expect(!model.canSave)
    }

    @Test func rejectsTooLongDescription() throws {
        let model = try model()
        model.description = String(repeating: "a", count: 256)
        #expect(model.descriptionError == "Description must be 255 characters or fewer")
        #expect(!model.canSave)
        model.description = String(repeating: "a", count: 255)
        #expect(model.descriptionError == nil)
        #expect(model.canSave)
    }

    @Test func recurringFormSavesExcludedFlag() throws {
        var row = template()
        row.isExcludedFromReports = true
        let model = try model(row)

        #expect(model.isExcludedFromReports)
        #expect(!model.canSave)

        model.isExcludedFromReports = false
        #expect(model.canSave)
        #expect(model.save())

        let body = try #require(try payloads().last)
        #expect(Set(body.keys) == ["isExcludedFromReports", "clientModifiedAt"])
        #expect(body["isExcludedFromReports"] == .bool(false))
        #expect(try !stored().isExcludedFromReports)
    }

    @Test func recurringFormDefaultsToIncludedAndSendsFlagOnlyWhenChanged() throws {
        let model = try model()
        #expect(!model.isExcludedFromReports)

        model.description = "Flat"
        #expect(model.save())
        #expect(try #require(try payloads().last)["isExcludedFromReports"] == nil)

        model.isExcludedFromReports = true
        #expect(model.save())
        #expect(try #require(try payloads().last)["isExcludedFromReports"] == .bool(true))
        #expect(try stored().isExcludedFromReports)
    }

    @Test func saveSendsOnlyChangedFields() throws {
        let model = try model()
        model.amountText = "650.50"
        model.description = "  Flat  "

        #expect(model.save())

        let body = try #require(try payloads().last)
        #expect(Set(body.keys).isSuperset(of: ["amount", "description"]))
        #expect(body["categoryId"] == nil)
        #expect(body["accountId"] == nil)
        #expect(body["frequency"] == nil)
        #expect(body["endDate"] == nil)
        #expect(body["nextDueDate"] == nil)
        #expect(body["startDate"] == nil)
        let row = try stored()
        #expect(row.amount == 650.5)
        #expect(row.description == "Flat")
    }

    @Test func addingEndDateSendsWireDay() throws {
        let model = try model()
        model.endDate = calendar.date(from: DateComponents(year: 2027, month: 3, day: 5))

        #expect(model.save())

        #expect(try stored().endDate == Fixtures.date("2027-03-05T12:00:00Z"))
    }

    @Test func removingEndDateClears() throws {
        let model = try model(template(end: "2026-12-31T12:00:00Z"))
        model.endDate = nil

        #expect(model.canSave)
        #expect(model.save())

        let body = try #require(try payloads().last)
        #expect(body["clearEndDate"] == .bool(true))
        #expect(try stored().endDate == nil)
    }

    @Test func unchangedEndDateIsNotSent() throws {
        let model = try model(template(end: "2026-12-31T12:00:00Z"))
        model.amountText = "700"

        #expect(model.save())

        let body = try #require(try payloads().last)
        #expect(body["endDate"] == nil)
        #expect(body["clearEndDate"] == nil)
    }

    @Test func changingFrequencyAndCategory() throws {
        let model = try model()
        model.frequency = .weekly
        model.categoryId = "cat-2"

        #expect(model.save())

        let row = try stored()
        #expect(row.frequency == "weekly")
        #expect(row.categoryId == "cat-2")
    }

    @Test func pauseDeactivates() throws {
        let model = try model()

        #expect(model.pause())

        #expect(!model.isActive)
        #expect(try stored().isActive == false)
    }

    @Test func resumeReactivatesWithNextOccurrence() throws {
        let model = try model(template(next: "2026-11-23T12:00:00Z", active: false))

        #expect(model.canResume)
        #expect(model.resumeBlockedReason == nil)
        #expect(model.resume())

        #expect(model.isActive)
        let row = try stored()
        #expect(row.isActive)
        #expect(row.nextDueDate == Fixtures.date("2026-12-23T12:00:00Z"))
    }

    @Test func resumeBlockedAfterEndDate() throws {
        let model = try model(template(start: "2026-01-10T12:00:00Z", end: "2026-12-30T12:00:00Z", active: false))

        #expect(!model.canResume)
        #expect(model.resumeBlockedReason == String(localized: "recurring.resume.unavailable"))
        #expect(!model.resume())
        #expect(model.errorMessage == String(localized: "recurring.resume.unavailable"))
        #expect(try stored().isActive == false)
    }

    @Test func resumeKeepsFutureNextDue() throws {
        let model = try model(template(next: "2027-01-23T12:00:00Z", active: false))

        #expect(model.resume())

        #expect(try stored().nextDueDate == Fixtures.date("2027-01-23T12:00:00Z"))
    }

    @Test func canResumeUsesLaterOfTodayAndNextDue() throws {
        let model = try model(
            template(
                start: "2026-01-10T12:00:00Z", next: "2027-02-10T12:00:00Z",
                end: "2027-01-20T12:00:00Z", active: false))

        #expect(!model.canResume)
        #expect(model.resumeBlockedReason == String(localized: "recurring.resume.unavailable"))
    }

    @Test func resumeUsesUTCDayAsToday() throws {
        let model = try model(
            template(frequency: "daily", next: "2026-12-01T12:00:00Z", active: false),
            now: Fixtures.date("2026-12-23T20:00:00Z"))

        #expect(model.resume())

        #expect(try stored().nextDueDate == Fixtures.date("2026-12-23T12:00:00Z"))
    }

    @Test func addEndDateDefaultsToLocalDayOfNextDue() throws {
        let model = try model(template(next: "2027-01-23T12:00:00Z"))

        model.addEndDate()

        let expected = calendar.date(from: DateComponents(year: 2027, month: 1, day: 23))
        #expect(model.endDate == expected)
        #expect(model.minimumEndDate == expected)
    }

    @Test func endDateBeforeNextDueBlocksSave() throws {
        let model = try model(template(next: "2027-01-23T12:00:00Z"))
        model.endDate = calendar.date(from: DateComponents(year: 2027, month: 1, day: 22))

        #expect(!model.canSave)
        #expect(model.endDateError == String(localized: "validation.recurring.endBeforeNext"))
        #expect(!model.save())

        model.endDate = calendar.date(from: DateComponents(year: 2027, month: 1, day: 23))
        #expect(model.endDateError == nil)
        #expect(model.canSave)
    }

    @Test func wholeOnlyCurrencyParsesLikeTransactionForm() throws {
        let model = try model(template(amount: 150_000, account: "acc-vnd"), extra: [Fixtures.account("acc-vnd", currency: "VND")])

        #expect(model.amountText == "150000")
        model.amountText = "200.5"
        #expect(model.amountText == "200")
        #expect(model.canSave)
        #expect(model.save())
        #expect(try stored().amount == 200)
    }

    @Test func deleteRemovesTemplate() throws {
        let model = try model()

        #expect(model.delete())

        #expect(try store.record(.recurringTransaction, id: "rec-1")?.deletedLocally == true)
    }

    @Test func numberPadKeysEditTheAmount() throws {
        let model = try model()
        while !model.amountText.isEmpty { model.apply(.delete) }
        for key in [NumberPadKey.digit(7), .decimal, .digit(5)] { model.apply(key) }

        #expect(model.amountText == "7.5")
        #expect(!model.isWholeOnly)
    }
}
