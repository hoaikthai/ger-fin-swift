import Foundation
import Testing

@testable import GerFin

@MainActor
struct SettingsRepositoryTests {
    let store: LocalStore
    let repository: SettingsRepository

    init() throws {
        store = try Fixtures.store()
        repository = SettingsRepository(store: store, writer: ChangeWriter(store: store))
    }

    private func hidden() throws -> [String] {
        try #require(try store.record(.userSettings, id: "settings-1")).decoded(UserSettingsDTO.self).hiddenCategoryIds
    }

    @Test func hideAppendsId() throws {
        try Fixtures.seed(store, [Fixtures.settings()])

        try repository.setCategoryHidden("c1", hidden: true)

        #expect(try hidden() == ["c1"])
        let body = try #require(try store.changes().first).payloadValue()
        #expect(body["hiddenCategoryIds"] == .array([.string("c1")]))
        guard case .object(let object) = body else {
            Issue.record("not an object")
            return
        }
        #expect(Set(object.keys) == ["hiddenCategoryIds", "clientModifiedAt"])
    }

    @Test func unhideRemovesId() throws {
        try Fixtures.seed(store, [Fixtures.settings(hiddenCategoryIds: ["c1", "c2"])])

        try repository.setCategoryHidden("c1", hidden: false)

        #expect(try hidden() == ["c2"])
        let body = try #require(try store.changes().first).payloadValue()
        #expect(body["hiddenCategoryIds"] == .array([.string("c2")]))
    }

    @Test func hideTwiceKeepsOneEntry() throws {
        try Fixtures.seed(store, [Fixtures.settings()])

        try repository.setCategoryHidden("c1", hidden: true)
        try repository.setCategoryHidden("c1", hidden: true)

        #expect(try hidden() == ["c1"])
        #expect(try store.changes().count == 1)
    }

    @Test func unhideWhenVisibleWritesNothing() throws {
        try Fixtures.seed(store, [Fixtures.settings()])

        try repository.setCategoryHidden("c1", hidden: false)

        #expect(try store.changes().isEmpty)
    }

    @Test func hideMergesIntoUnsentSettingsChange() throws {
        try Fixtures.seed(store, [Fixtures.settings()])

        try repository.setCategoryHidden("c1", hidden: true)
        try repository.setCategoryHidden("c2", hidden: true)

        let changes = try store.changes()
        #expect(changes.count == 1)
        #expect(try changes[0].payloadValue()["hiddenCategoryIds"] == .array([.string("c1"), .string("c2")]))
    }

    @Test func noSettingsThrowsUnavailable() throws {
        #expect(throws: SettingsRepository.RepositoryError.settingsUnavailable) {
            try repository.setCategoryHidden("c1", hidden: true)
        }
    }

    @Test func createThenHideQueuesCreateFirst() throws {
        try Fixtures.seed(store, [Fixtures.settings()])
        let categories = CategoryRepository(store: store, writer: ChangeWriter(store: store))
        let created = try categories.create(name: "Pets", type: .expense, parentId: nil, icon: "\u{1F355}")

        try repository.setCategoryHidden(created.id, hidden: true)

        let changes = try store.changes()
        #expect(changes.count == 2)
        let create = try #require(changes.first { $0.changeTarget.entity == .category })
        let settings = try #require(changes.first { $0.changeTarget.entity == .userSettings })
        #expect(create.seq < settings.seq)
    }

    @Test func hideAfterCreateMovesMergedSettingsChangeAfterCreate() throws {
        try Fixtures.seed(store, [Fixtures.settings()])
        let categories = CategoryRepository(store: store, writer: ChangeWriter(store: store))
        try repository.setCategoryHidden("d1", hidden: true)
        let created = try categories.create(name: "Pets", type: .expense, parentId: nil, icon: "\u{1F355}")

        try repository.setCategoryHidden(created.id, hidden: true)

        let changes = try store.changes()
        let settings = changes.filter { $0.changeTarget.entity == .userSettings }
        #expect(settings.count == 1)
        let create = try #require(changes.first { $0.changeTarget.entity == .category })
        let merged = try #require(settings.first)
        #expect(create.seq < merged.seq)
        #expect(try merged.payloadValue()["hiddenCategoryIds"] == .array([.string("d1"), .string(created.id)]))
    }

    private func row() throws -> UserSettingsDTO {
        try #require(try store.record(.userSettings, id: "settings-1")).decoded(UserSettingsDTO.self)
    }

    @Test func setBaseCurrencyWritesRowAndPayload() throws {
        try Fixtures.seed(store, [Fixtures.settings()])

        try repository.setBaseCurrency("USD")

        #expect(try row().baseCurrency == "USD")
        let body = try #require(try store.changes().first).payloadValue()
        #expect(body["baseCurrency"] == .string("USD"))
        guard case .object(let object) = body else {
            Issue.record("not an object")
            return
        }
        #expect(Set(object.keys) == ["baseCurrency", "clientModifiedAt"])
    }

    @Test func setDefaultAccountSendsId() throws {
        try Fixtures.seed(store, [Fixtures.settings()])

        try repository.setDefaultAccount("a1")

        #expect(try row().defaultAccountId == "a1")
        #expect(try #require(try store.changes().first).payloadValue()["defaultAccountId"] == .string("a1"))
    }

    @Test func clearDefaultAccountSendsEmptyString() throws {
        try Fixtures.seed(store, [Fixtures.settings(defaultAccountId: "a1")])

        try repository.setDefaultAccount(nil)

        #expect(try row().defaultAccountId == nil)
        #expect(try #require(try store.changes().first).payloadValue()["defaultAccountId"] == .string(""))
    }

    @Test func setFirstWeekdayWritesNumber() throws {
        try Fixtures.seed(store, [Fixtures.settings()])

        try repository.setFirstWeekday(2)

        #expect(try row().firstWeekday == 2)
        #expect(try #require(try store.changes().first).payloadValue()["firstWeekday"] == .number(2))
    }

    @Test func sameValueWritesNothing() throws {
        try Fixtures.seed(store, [Fixtures.settings(baseCurrency: "VND", defaultAccountId: "a1", firstWeekday: 3)])

        try repository.setBaseCurrency("VND")
        try repository.setDefaultAccount("a1")
        try repository.setFirstWeekday(3)

        #expect(try store.changes().isEmpty)
    }

    @Test func sameValueWritesNothingForNilDefault() throws {
        try Fixtures.seed(store, [Fixtures.settings()])

        try repository.setDefaultAccount(nil)

        #expect(try store.changes().isEmpty)
    }

    @Test func writersWithoutSettingsThrow() throws {
        #expect(throws: SettingsRepository.RepositoryError.settingsUnavailable) {
            try repository.setBaseCurrency("USD")
        }
        #expect(throws: SettingsRepository.RepositoryError.settingsUnavailable) {
            try repository.setDefaultAccount("a1")
        }
        #expect(throws: SettingsRepository.RepositoryError.settingsUnavailable) {
            try repository.setFirstWeekday(2)
        }
    }

    @Test func defaultAccountQueuesAfterUnsentAccountCreate() throws {
        try Fixtures.seed(store, [Fixtures.settings()])
        let accounts = AccountRepository(store: store, writer: ChangeWriter(store: store))
        try repository.setBaseCurrency("USD")
        let created = try accounts.create(
            name: "Cash", currency: "USD", initialBalance: 0, description: nil, icon: EmojiIcon.accountFallback)

        try repository.setDefaultAccount(created.id)

        let changes = try store.changes()
        let settings = changes.filter { $0.changeTarget.entity == .userSettings }
        #expect(settings.count == 1)
        let create = try #require(changes.first { $0.changeTarget.entity == .account })
        let merged = try #require(settings.first)
        #expect(create.seq < merged.seq)
        #expect(merged.seq == changes.map(\.seq).max())
        let body = try merged.payloadValue()
        #expect(body["baseCurrency"] == .string("USD"))
        #expect(body["defaultAccountId"] == .string(created.id))
    }

    private func settingsRow() throws -> UserSettingsDTO {
        try #require(try store.record(.userSettings, id: "settings-1")).decoded(UserSettingsDTO.self)
    }

    @Test func setRuleFallbackExpense() throws {
        try Fixtures.seed(store, [Fixtures.settings()])

        try repository.setRuleFallback("c1", for: .expense)

        #expect(try settingsRow().ruleExpenseCategoryId == "c1")
        let body = try #require(try store.changes().first).payloadValue()
        #expect(body["ruleExpenseCategoryId"] == .string("c1"))
        guard case .object(let object) = body else {
            Issue.record("not an object")
            return
        }
        #expect(Set(object.keys) == ["ruleExpenseCategoryId", "clientModifiedAt"])
    }

    @Test func setRuleFallbackIncome() throws {
        try Fixtures.seed(store, [Fixtures.settings()])

        try repository.setRuleFallback("c2", for: .income)

        #expect(try settingsRow().ruleIncomeCategoryId == "c2")
        let body = try #require(try store.changes().first).payloadValue()
        #expect(body["ruleIncomeCategoryId"] == .string("c2"))
    }

    @Test func clearingRuleFallbackSendsEmptyString() throws {
        try Fixtures.seed(store, [Fixtures.settings()])
        try repository.setRuleFallback("c1", for: .expense)

        try repository.setRuleFallback(nil, for: .expense)

        #expect(try settingsRow().ruleExpenseCategoryId == nil)
        let body = try #require(try store.changes().last).payloadValue()
        #expect(body["ruleExpenseCategoryId"] == .string(""))
    }

    @Test func unchangedRuleFallbackQueuesNothing() throws {
        try Fixtures.seed(store, [Fixtures.settings()])

        try repository.setRuleFallback(nil, for: .income)

        #expect(try store.changes().isEmpty)
    }
}
