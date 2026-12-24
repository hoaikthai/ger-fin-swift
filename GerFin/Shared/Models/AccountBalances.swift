import Foundation

enum AccountBalances {
    static func current(_ accounts: [AccountDTO], pending: [PendingEffect]) -> [String: Decimal] {
        var balances = Dictionary(accounts.map { ($0.id, $0.balance) }, uniquingKeysWith: { first, _ in first })
        for effect in pending {
            if let current = effect.current { balances[current.accountId]? += current.amount }
            if let base = effect.base { balances[base.accountId]? -= base.amount }
        }
        return balances
    }
}
