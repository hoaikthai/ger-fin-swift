import Foundation
import Testing
@testable import GerFin

struct ModelDecodingTests {
    private func decode<T: Decodable>(_ type: T.Type, _ json: String) throws -> T {
        try JSONCoding.makeDecoder().decode(type, from: Data(json.utf8))
    }

    @Test func decodesLoginResponse() throws {
        #expect(try decode(LoginResponse.self, #"{"access_token":"abc"}"#) == LoginResponse(accessToken: "abc"))
    }

    @Test func emptyResponseDecodesUserObjectAndMessageBodies() throws {
        _ = try decode(EmptyResponse.self, #"{"id":"u1","email":"a@b.co"}"#)
        _ = try decode(EmptyResponse.self, #"{"message":"If this email is not already registered, an account has been created."}"#)
    }

    @Test func decodesNetWorthIgnoringAccounts() throws {
        let json = #"{"total":25430000,"baseCurrency":"VND","accounts":[{"accountId":"a1","name":"Cash","currency":"VND","balance":1}]}"#
        #expect(try decode(NetWorth.self, json) == NetWorth(total: 25_430_000, baseCurrency: "VND"))
    }

    @Test func decodesCashFlowActual() throws {
        let json = #"{"period":{"from":"2026-10-01","to":"2026-10-06"},"actual":{"income":8500000,"expense":6200000,"net":2300000},"projected":{"income":0,"expense":0,"net":0},"recurring":{"income":0,"expense":0}}"#
        #expect(try decode(CashFlow.self, json).actual == CashFlowSummary(income: 8_500_000, expense: 6_200_000, net: 2_300_000))
    }

    @Test func identifiesOverallMonthlyBudget() throws {
        let json = #"""
        [{"id":"b1","seriesId":"s","categoryId":"c1","userId":"u","periodType":"monthly","periodStart":"2026-10-01T00:00:00Z","periodEnd":"2026-10-31T00:00:00Z","amount":100,"currency":"VND","carriedOver":0,"rollover":false,"isActive":true},
         {"id":"b2","seriesId":"s","categoryId":null,"userId":"u","periodType":"monthly","periodStart":"2026-10-01T00:00:00Z","periodEnd":"2026-10-31T00:00:00Z","amount":100,"currency":"VND","carriedOver":0,"rollover":false,"isActive":true},
         {"id":"b3","seriesId":"s","categoryId":null,"userId":"u","periodType":"yearly","periodStart":"2026-01-01T00:00:00Z","periodEnd":"2026-12-31T00:00:00Z","amount":100,"currency":"VND","carriedOver":0,"rollover":false,"isActive":true}]
        """#
        let budgets = try decode([Budget].self, json)
        #expect(budgets.map(\.isOverallMonthly) == [false, true, false])
    }

    @Test func decodesBudgetDetail() throws {
        let json = #"{"id":"b2","categoryId":null,"periodType":"monthly","currency":"VND","isActive":true,"progress":{"effectiveCap":5000000,"spent":3200000,"remaining":1800000,"percentUsed":64,"isOverBudget":false}}"#
        #expect(try decode(BudgetDetail.self, json) == BudgetDetail(currency: "VND", progress: BudgetProgress(remaining: 1_800_000)))
    }

    @Test func decodesTransactionWithNestedCategoryAndAccount() throws {
        let json = #"""
        [{"id":"t1","type":"expense","amount":450000,"description":"Grocery Shopping","categoryId":"c1",
          "category":{"id":"c1","name":"Food & Dining","type":"expense","isDefault":true,"userId":null,"parentId":null},
          "userId":"u1","accountId":"a1",
          "account":{"id":"a1","name":"Wallet","currency":"USD","balance":10,"isActive":true,"userId":"u1"},
          "transactionDate":"2024-01-14T09:00:00.123456Z","createdAt":"2024-01-14T09:00:00Z","updatedAt":"2024-01-14T09:00:00Z",
          "baseCurrency":"VND"}]
        """#
        let tx = try #require(try decode([Transaction].self, json).first)
        #expect(tx.type == .expense)
        #expect(tx.isIncome == false)
        #expect(tx.category?.name == "Food & Dining")
        #expect(tx.currency == "USD")
    }

    @Test func transactionCurrencyFallsBackToBase() throws {
        let json = #"{"id":"t2","type":"income","amount":1,"description":"x","transactionDate":"2024-01-14T09:00:00Z","baseCurrency":"VND"}"#
        let tx = try decode(Transaction.self, json)
        #expect(tx.currency == "VND")
        #expect(tx.isIncome)
    }
}
