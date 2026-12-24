import Foundation
import Testing

@testable import GerFin

@MainActor
struct AccountBalancesTests {
    @Test func accountDecodesWithoutInitialBalance() throws {
        let json = Data(#"{"id":"a","name":"A","currency":"VND","balance":1,"isActive":true}"#.utf8)
        let account = try JSONCoding.decoder.decode(AccountDTO.self, from: json)
        #expect(account.initialBalance == nil)
    }

    @Test func currentBalancesMatchNetWorth() {
        let accounts = [Fixtures.account("a", balance: 1_000_000), Fixtures.account("b", balance: 500_000)]
        let pending = [
            PendingEffect(current: Fixtures.transaction("created", amount: -50_000, account: "a"), base: nil),
            PendingEffect(
                current: Fixtures.transaction("moved", amount: -30_000, account: "b"),
                base: Fixtures.transaction("moved", amount: -20_000, account: "a")),
            PendingEffect(current: nil, base: Fixtures.transaction("deleted", amount: 10_000, account: "b")),
        ]

        let balances = AccountBalances.current(accounts, pending: pending)

        #expect(balances == ["a": 970_000, "b": 460_000])
        let netWorth = DashboardFigures(accounts: accounts, baseCurrency: "VND", rates: [:]).netWorth(pending: pending)
        #expect(balances.values.reduce(0, +) == netWorth.amount)
    }
}
