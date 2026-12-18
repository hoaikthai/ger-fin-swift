import Foundation
import Observation

@MainActor
@Observable
final class AccountListModel {
    private(set) var active: [AccountRowItem] = []
    private(set) var archived: [AccountRowItem] = []
    private(set) var errorMessage: String?

    @ObservationIgnored private let reader: LocalReader

    init(reader: LocalReader) {
        self.reader = reader
    }

    var revision: Int { reader.revision }

    var isEmpty: Bool { active.isEmpty && archived.isEmpty }

    func reload() {
        do {
            let accounts = TransactionFormModel.sortedByName(try reader.all(AccountDTO.self))
            let balances = AccountBalances.current(accounts, pending: try reader.pendingEffects())
            let statuses = try reader.rowStatuses()
            let items = accounts.map { account in
                (account.isActive, AccountRowItem(id: account.id, name: account.name, currency: account.currency,
                                                  balance: balances[account.id] ?? account.balance,
                                                  status: statuses[account.id]))
            }
            active = items.filter(\.0).map(\.1)
            archived = items.filter { !$0.0 }.map(\.1)
            errorMessage = nil
        } catch {
            errorMessage = String(localized: "errors.unexpected")
        }
    }
}
