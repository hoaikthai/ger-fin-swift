import Foundation
import Testing

@testable import GerFin

@MainActor
struct EventFiguresTests {
    let rates = ["VND": 25_000.0]
    let accounts = [
        Fixtures.account("vnd", currency: "VND"), Fixtures.account("usd", currency: "USD"),
        Fixtures.account("jpy", currency: "JPY"),
    ]

    private func figures(_ transactions: [TransactionDTO]) -> EventFigures {
        EventFigures(transactions: transactions, accounts: accounts, baseCurrency: "VND", rates: rates)
    }

    @Test func emptyIsZero() {
        let result = figures([])
        #expect(result.spent == 0 && result.income == 0 && result.net == 0)
        #expect(result.transactionCount == 0)
        #expect(!result.isApproximate)
    }

    @Test func sumsExpensesAndIncome() {
        let result = figures([
            Fixtures.transaction("a", amount: -100, account: "vnd"),
            Fixtures.transaction("b", amount: 30, account: "vnd"),
        ])
        #expect(result.spent == 100)
        #expect(result.income == 30)
        #expect(result.net == -70)
        #expect(result.transactionCount == 2)
    }

    @Test func leavesTransferLegsAndExcludedRowsOut() {
        var excluded = Fixtures.transaction("x", amount: -500, account: "vnd")
        excluded.isExcludedFromReports = true
        let result = figures([
            Fixtures.transaction("a", amount: -100, account: "vnd"),
            Fixtures.transaction("leg", amount: -900, account: "vnd", relatedId: "other"),
            excluded,
        ])
        #expect(result.spent == 100)
        #expect(result.transactionCount == 3)
        #expect(!result.isApproximate)
    }

    @Test func convertsForeignCurrency() {
        let result = figures([Fixtures.transaction("a", amount: -2, account: "usd")])
        #expect(result.spent == 50_000)
        #expect(!result.isApproximate)
    }

    @Test func missingRateIsApproximateAndLeftOut() {
        let result = figures([
            Fixtures.transaction("a", amount: -100, account: "vnd"),
            Fixtures.transaction("b", amount: -7, account: "jpy"),
        ])
        #expect(result.spent == 100)
        #expect(result.isApproximate)
        #expect(result.transactionCount == 2)
    }

    @Test func unknownAccountIsApproximate() {
        let result = figures([Fixtures.transaction("a", amount: -100, account: "gone")])
        #expect(result.spent == 0)
        #expect(result.isApproximate)
    }
}
