import Foundation
import Testing

@testable import GerFin

struct SyncDTOsTests {
    /// Shaped like `GET /sync/changes` from the Go API (raw model rows; `clientModifiedAt` omitted when null).
    static let feedJSON = #"""
        {
          "changes": {
            "accounts": [{"id":"a1","createdAt":"2026-10-01T00:00:00Z","updatedAt":"2026-10-01T00:00:00Z","seq":11,
                          "name":"Wallet","currency":"VND","balance":1500000,"isActive":true,"userId":"u1"}],
            "categories": [{"id":"c1","createdAt":"2026-10-01T00:00:00Z","updatedAt":"2026-10-01T00:00:00Z","seq":3,
                            "name":"Food","type":"expense","isDefault":true,"userId":null,"parentId":null}],
            "transactions": [{"id":"t1","createdAt":"2026-10-02T00:00:00Z","updatedAt":"2026-10-02T00:00:00Z","seq":12,
                              "clientModifiedAt":"2026-10-02T08:00:00.123456Z","type":"expense","amount":-45000,
                              "description":"Lunch","categoryId":"c1","userId":"u1","accountId":"a1",
                              "transactionDate":"2026-10-02T07:30:00Z"}],
            "budgets": [{"id":"b1","createdAt":"2026-10-01T00:00:00Z","updatedAt":"2026-10-01T00:00:00Z","seq":5,
                         "seriesId":"s1","categoryId":null,"userId":"u1","periodType":"monthly",
                         "periodStart":"2026-10-01T00:00:00Z","periodEnd":"2026-10-31T00:00:00Z","amount":8000000,
                         "currency":"VND","carriedOver":0,"rollover":false,"isActive":true}],
            "recurringTransactions": [],
            "userSettings": [{"id":"s1","createdAt":"2026-10-01T00:00:00Z","updatedAt":"2026-10-01T00:00:00Z","seq":2,
                              "userId":"u1","cashFlowMonths":3,"yearOverYearYears":2,"baseCurrency":"VND","defaultAccountId":null}]
          },
          "deleted": [{"entity":"transaction","id":"t0"}],
          "cursor": 12,
          "hasMore": false
        }
        """#

    @Test func decodesFeedPage() throws {
        let page = try JSONCoding.decoder.decode(SyncChanges.self, from: Data(Self.feedJSON.utf8))

        #expect(page.cursor == 12)
        #expect(page.hasMore == false)
        #expect(page.deleted == [SyncChanges.Deleted(entity: "transaction", id: "t0")])
        #expect(page.changes.accounts.first?.balance == 1_500_000)
        #expect(page.changes.categories.first?.userId == nil)
        let tx = try #require(page.changes.transactions.first)
        #expect(tx.amount == -45_000)
        #expect(tx.relatedTransactionId == nil)
        #expect(tx.clientModifiedAt != nil)
        #expect(page.changes.budgets.first?.categoryId == nil)
        #expect(page.changes.userSettings.first?.baseCurrency == "VND")
        #expect(page.changes.accounts.first?.clientModifiedAt == nil)
    }

    @Test func categoryWithoutIconDecodesNil() throws {
        let json = #"{"id":"c1","name":"Food","type":"expense","isDefault":false}"#
        let category = try JSONCoding.decoder.decode(CategoryDTO.self, from: Data(json.utf8))

        #expect(category.icon == nil)
    }

    @Test func categoryDecodesIcon() throws {
        let json = #"{"id":"c1","name":"Food","type":"expense","isDefault":false,"icon":"\#u{1F355}"}"#
        let category = try JSONCoding.decoder.decode(CategoryDTO.self, from: Data(json.utf8))

        #expect(category.icon == "\u{1F355}")
    }

    @Test func eventDecodesIconOrNil() throws {
        let with = #"{"id":"e1","name":"Trip","icon":"\#u{1F3D4}\#u{FE0F}"}"#
        let without = #"{"id":"e1","name":"Trip"}"#

        #expect(try JSONCoding.decoder.decode(EventDTO.self, from: Data(with.utf8)).icon == "\u{1F3D4}\u{FE0F}")
        #expect(try JSONCoding.decoder.decode(EventDTO.self, from: Data(without.utf8)).icon == nil)
    }

    @Test func eventEncodesIcon() throws {
        let data = try JSONCoding.makeEncoder().encode(EventDTO(id: "e1", name: "Trip", icon: "\u{1F3D4}\u{FE0F}"))

        #expect(try JSONValue.decode(from: data)["icon"] == .string("\u{1F3D4}\u{FE0F}"))
    }

    @Test func feedPageDecodesPeopleAndDebtEntries() throws {
        let json = #"""
            {"changes":{"accounts":[],"categories":[],"transactions":[],"budgets":[],"recurringTransactions":[],"userSettings":[],
            "people":[{"id":"p-1","userId":"u","name":"Anna","clientModifiedAt":"2026-10-05T09:00:00Z","seq":3}],
            "debtEntries":[{"id":"d-1","userId":"u","personId":"p-1","kind":"lent","amount":50.5,"currency":"EUR",
            "entryDate":"2026-10-05T09:00:00Z","description":"Dinner","transactionId":null,"seq":4}]},
            "deleted":[],"cursor":4,"hasMore":false}
            """#
        let page = try JSONCoding.decoder.decode(SyncChanges.self, from: Data(json.utf8))

        #expect(page.changes.people.map(\.name) == ["Anna"])
        #expect(page.changes.debtEntries.first?.amount == 50.5)
        #expect(page.changes.debtEntries.first?.kind == .lent)
        #expect(page.changes.debtEntries.first?.transactionId == nil)
        #expect(try page.storedRows().map(\.0) == [.person, .debtEntry])
    }

    @Test func feedPageWithoutPeopleOrDebtEntriesDecodes() throws {
        let json =
            #"{"changes":{"accounts":[],"categories":[],"transactions":[],"budgets":[],"recurringTransactions":[],"userSettings":[]},"deleted":[],"cursor":1,"hasMore":false}"#
        let page = try JSONCoding.decoder.decode(SyncChanges.self, from: Data(json.utf8))

        #expect(page.changes.people.isEmpty)
        #expect(page.changes.debtEntries.isEmpty)
    }

    @Test func decodesCategoryRules() throws {
        let json = #"""
            {"changes":{"accounts":[],"categories":[],"transactions":[],"budgets":[],"recurringTransactions":[],"userSettings":[],
            "categoryRules":[{"id":"r1","keyword":"GRAB","categoryId":"c1","userId":"u1","createdAt":"2026-12-31T00:00:00Z"}]},
            "deleted":[],"cursor":1,"hasMore":false}
            """#
        let page = try JSONCoding.decoder.decode(SyncChanges.self, from: Data(json.utf8))

        #expect(page.changes.categoryRules.map(\.keyword) == ["GRAB"])
        #expect(page.changes.categoryRules.first?.categoryId == "c1")
        #expect(try page.storedRows().map(\.0) == [.categoryRule])
    }

    @Test func feedPageWithoutCategoryRulesDecodesEmpty() throws {
        let json =
            #"{"changes":{"accounts":[],"categories":[],"transactions":[],"budgets":[],"recurringTransactions":[],"userSettings":[]},"deleted":[],"cursor":1,"hasMore":false}"#
        let page = try JSONCoding.decoder.decode(SyncChanges.self, from: Data(json.utf8))

        #expect(page.changes.categoryRules.isEmpty)
    }

    @Test func decodesRuleFallbacks() throws {
        let with =
            #"{"id":"s1","baseCurrency":"VND","ruleExpenseCategoryId":"c-exp","ruleIncomeCategoryId":"c-inc"}"#
        let without = #"{"id":"s1","baseCurrency":"VND"}"#
        let decoded = try JSONCoding.decoder.decode(UserSettingsDTO.self, from: Data(with.utf8))
        let missing = try JSONCoding.decoder.decode(UserSettingsDTO.self, from: Data(without.utf8))

        #expect(decoded.ruleExpenseCategoryId == "c-exp")
        #expect(decoded.ruleIncomeCategoryId == "c-inc")
        #expect(missing.ruleExpenseCategoryId == nil)
        #expect(missing.ruleIncomeCategoryId == nil)
    }

    @Test func debtKindSignsAndTransactionTypes() {
        #expect([DebtKind.lent, .repaid, .borrowed, .collected].map(\.sign) == [1, 1, -1, -1])
        #expect([DebtKind.lent, .repaid, .borrowed, .collected].map(\.transactionType) == [.expense, .expense, .income, .income])
    }

    @Test func settingsDecodeMissingHiddenListAsEmpty() throws {
        let json = #"{"id":"s1","cashFlowMonths":3,"yearOverYearYears":2,"baseCurrency":"VND"}"#
        let settings = try JSONCoding.decoder.decode(UserSettingsDTO.self, from: Data(json.utf8))

        #expect(settings.hiddenCategoryIds == [])
    }

    @Test func decodesMissingIsRepeatingAsTrue() throws {
        let json =
            #"{"id":"b","seriesId":"s","periodType":"monthly","periodStart":"2026-10-01T00:00:00Z","periodEnd":"2026-10-31T00:00:00Z","amount":10,"currency":"VND"}"#
        let budget = try JSONCoding.decoder.decode(BudgetDTO.self, from: Data(json.utf8))

        #expect(budget.isRepeating)
    }

    @Test func decodesIsRepeatingFalse() throws {
        let json =
            #"{"id":"b","seriesId":"s","periodType":"custom","periodStart":"2026-10-01T00:00:00Z","periodEnd":"2026-10-31T00:00:00Z","amount":10,"currency":"VND","isRepeating":false}"#
        let budget = try JSONCoding.decoder.decode(BudgetDTO.self, from: Data(json.utf8))

        #expect(budget.isRepeating == false)
    }

    @Test func decodesMissingFirstWeekdayAsZero() throws {
        let json = #"{"id":"s1","baseCurrency":"VND"}"#
        let settings = try JSONCoding.decoder.decode(UserSettingsDTO.self, from: Data(json.utf8))

        #expect(settings.firstWeekday == 0)
    }

    @Test func decodesFirstWeekday() throws {
        let json = #"{"id":"s1","baseCurrency":"VND","firstWeekday":2}"#
        let settings = try JSONCoding.decoder.decode(UserSettingsDTO.self, from: Data(json.utf8))

        #expect(settings.firstWeekday == 2)
    }

    @Test func settingsRoundTripHiddenList() throws {
        let settings = UserSettingsDTO(id: "s1", baseCurrency: "VND", hiddenCategoryIds: ["c1", "c2"])
        let data = try JSONCoding.makeEncoder().encode(settings)

        let decoded = try JSONCoding.decoder.decode(UserSettingsDTO.self, from: data)
        #expect(decoded.hiddenCategoryIds == ["c1", "c2"])
        #expect(try JSONValue.decode(from: data)["hiddenCategoryIds"] == .array([.string("c1"), .string("c2")]))
    }

    @Test func storedRowsKeepEntityIdAndTransactionDate() throws {
        let page = try JSONCoding.decoder.decode(SyncChanges.self, from: Data(Self.feedJSON.utf8))
        let rows = try page.storedRows()

        #expect(rows.map { $0.0 } == [.account, .category, .transaction, .budget, .userSettings])
        let tx = try #require(rows.first { $0.0 == .transaction }?.1)
        #expect(tx.id == "t1")
        #expect(tx.date == JSONCoding.parseDate("2026-10-02T07:30:00Z"))
        #expect(rows.first { $0.0 == .account }?.1.date == .distantPast)
    }

    @Test func storedRowFromPushReplyIgnoresNestedObjects() throws {
        let reply = try JSONValue.decode(
            from: Data(
                #"""
                {"id":"t9","type":"income","amount":10,"description":"Gift","categoryId":"c2","accountId":"a1",
                 "transactionDate":"2026-10-03T00:00:00Z","account":{"id":"a1","currency":"VND"},"baseAmount":10,"baseCurrency":"VND"}
                """#.utf8))

        let row = try SyncEntity.transaction.storedRow(from: reply)
        let decoded = try JSONCoding.decoder.decode(TransactionDTO.self, from: row.json)

        #expect(row.id == "t9")
        #expect(decoded.type == .income)
        #expect(decoded.accountId == "a1")
    }

    @Test func nilOptionalsAreOmittedWhenEncoding() throws {
        let row = TransactionDTO(
            id: "t1", type: .expense, amount: -1, description: "x", categoryId: "c", accountId: "a",
            transactionDate: Date(timeIntervalSince1970: 0))
        let value = try JSONValue.encoded(row)
        #expect(value["relatedTransactionId"] == nil)
        #expect(value["clientModifiedAt"] == nil)
        #expect(value["id"] == .string("t1"))
    }

    @Test func jsonValueMergingReplacesKeys() {
        let base = JSONValue.object(["a": .number(1), "b": .string("x")])
        let merged = base.merging(.object(["b": .string("y"), "c": .bool(true)]))
        #expect(merged == .object(["a": .number(1), "b": .string("y"), "c": .bool(true)]))
    }

    @Test func jsonValueRoundTripsAndDecodesDates() throws {
        let date = Date(timeIntervalSince1970: 1_800_000_000)
        let value = JSONValue.object(["when": .date(date), "n": .null, "list": .array([.number(2)])])
        let restored = try JSONValue.decode(from: try value.data())
        #expect(restored == value)

        struct Holder: Decodable { let when: Date }
        #expect(try value.decoded(as: Holder.self).when == date)
    }

    @Test func changeTargetMapsToEntity() {
        #expect(ChangeTarget(.recurringTransaction) == .recurringTransaction)
        #expect(ChangeTarget.transfer.entity == .transaction)
        #expect(SyncEntity.recurringTransaction.path == "recurring-transactions")
        #expect(SyncEntity.userSettings.path == "users/settings")
    }

    @Test(arguments: ["0.1", "-50000", "12345678901.23", "-9999999999999.99"])
    func decodesMoneyExactly(text: String) throws {
        let expected = try #require(Decimal(string: text))
        let json =
            #"{"id":"t","type":"expense","amount":\#(text),"description":"d","categoryId":"c","accountId":"a","transactionDate":"2026-10-02T07:30:00Z"}"#
        let decoded = try JSONCoding.decoder.decode(TransactionDTO.self, from: Data(json.utf8))
        let stored = try JSONCoding.decoder.decode(TransactionDTO.self, from: StoredRow(decoded).json)
        let throughJSONValue = try JSONValue.decode(from: Data(json.utf8)).decoded(as: TransactionDTO.self)

        #expect(decoded.amount == expected)
        #expect(stored.amount == expected)
        #expect(throughJSONValue.amount == expected)
    }

    @Test func decodesBalancesAndBudgetAmountsExactly() throws {
        let account = #"{"id":"a","name":"W","currency":"USD","balance":0.3,"initialBalance":0.1,"isActive":true}"#
        let budget =
            #"{"id":"b","seriesId":"s","periodType":"monthly","periodStart":"2026-10-01T00:00:00Z","periodEnd":"2026-10-31T00:00:00Z","amount":12345678901.23,"currency":"USD","carriedOver":0.7}"#
        let decodedAccount = try JSONCoding.decoder.decode(AccountDTO.self, from: Data(account.utf8))
        let decodedBudget = try JSONCoding.decoder.decode(BudgetDTO.self, from: Data(budget.utf8))

        #expect(decodedAccount.balance == Decimal(string: "0.3"))
        #expect(decodedAccount.initialBalance == Decimal(string: "0.1"))
        #expect(decodedBudget.amount == Decimal(string: "12345678901.23"))
        #expect(decodedBudget.carriedOver == Decimal(string: "0.7"))
    }
}
