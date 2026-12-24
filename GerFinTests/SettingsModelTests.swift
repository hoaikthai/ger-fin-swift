import Foundation
import Testing

@testable import GerFin

@MainActor
struct SettingsModelTests {
    let store: LocalStore

    init() throws {
        store = try Fixtures.store()
    }

    private func calendar(firstWeekday: Int) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = Locale(identifier: "en_US_POSIX")
        calendar.firstWeekday = firstWeekday
        return calendar
    }

    private func makeModel(firstWeekday: Int = 1) -> SettingsModel {
        let model = SettingsModel(
            reader: LocalReader(store: store),
            repository: SettingsRepository(store: store, writer: ChangeWriter(store: store)),
            phoneCalendar: calendar(firstWeekday: firstWeekday))
        model.load()
        return model
    }

    private func account(_ id: String, name: String, isActive: Bool = true) -> AccountDTO {
        AccountDTO(id: id, name: name, currency: "VND", balance: 0, isActive: isActive)
    }

    private func storedWeekday() throws -> Int {
        try #require(try store.record(.userSettings, id: "settings-1")).decoded(UserSettingsDTO.self).firstWeekday
    }

    @Test func loadsStoredValues() throws {
        try Fixtures.seed(
            store,
            [
                account("a1", name: "Cash"),
                Fixtures.settings(baseCurrency: "VND", defaultAccountId: "a1", firstWeekday: 2),
            ])

        let model = makeModel()

        #expect(model.isAvailable)
        #expect(model.baseCurrency == "VND")
        #expect(model.defaultAccountId == "a1")
        #expect(model.firstWeekday == 2)
    }

    @Test func currenciesMatchAccountForm() throws {
        try store.setRates(["EUR": 1])
        try Fixtures.seed(store, [Fixtures.settings(baseCurrency: "VND")])

        #expect(makeModel().currencies == ["EUR", "USD", "VND"])
    }

    @Test func accountsActiveSortedByName() throws {
        try Fixtures.seed(
            store,
            [
                account("a", name: "Zeta"), account("b", name: "alpha"),
                account("c", name: "Old", isActive: false), Fixtures.settings(),
            ])

        #expect(makeModel().accounts.map(\.id) == ["b", "a"])
    }

    @Test func archivedDefaultShowsLastUsed() throws {
        try Fixtures.seed(
            store,
            [
                account("a1", name: "Old", isActive: false),
                Fixtures.settings(defaultAccountId: "a1"),
            ])

        #expect(makeModel().defaultAccountId == nil)
    }

    @Test func weekChoicesFollowPhoneOrder() throws {
        try Fixtures.seed(store, [Fixtures.settings()])

        let model = makeModel(firstWeekday: 2)

        #expect(model.weekdayChoices == [2, 3, 4, 5, 6, 7, 1])
        #expect(model.phoneChoiceLabel == "Phone (Monday)")
        #expect(model.dayName(1) == "Sunday")
    }

    @Test func setFirstWeekdayUpdatesValue() throws {
        try Fixtures.seed(store, [Fixtures.settings()])
        let model = makeModel()

        model.setFirstWeekday(1)

        #expect(model.firstWeekday == 1)
        #expect(try storedWeekday() == 1)
    }

    @Test func setBaseCurrencyUpdatesValue() throws {
        try Fixtures.seed(store, [Fixtures.settings(baseCurrency: "VND")])
        let model = makeModel()

        model.setBaseCurrency("EUR")

        #expect(model.baseCurrency == "EUR")
        #expect(model.currencies.contains("EUR"))
    }

    @Test func selectingLastUsedClearsDefault() throws {
        try Fixtures.seed(store, [account("a1", name: "Cash"), Fixtures.settings(defaultAccountId: "a1")])
        let model = makeModel()

        model.setDefaultAccount(nil)

        #expect(model.defaultAccountId == nil)
        let stored = try #require(try store.record(.userSettings, id: "settings-1")).decoded(UserSettingsDTO.self)
        #expect(stored.defaultAccountId == nil)
    }

    @Test func withoutSettingsRowIsUnavailable() throws {
        let model = makeModel()

        model.setFirstWeekday(3)
        model.setBaseCurrency("EUR")
        model.setDefaultAccount("a1")

        #expect(!model.isAvailable)
        #expect(model.baseCurrency == "USD")
        #expect(model.defaultAccountId == nil)
        #expect(model.firstWeekday == 0)
        #expect(model.errorMessage == nil)
        #expect(try store.changes().isEmpty)
    }
}
