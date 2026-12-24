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
            let accounts = try reader.all(AccountDTO.self).sortedByName()
            let balances = AccountBalances.current(accounts, pending: try reader.pendingEffects())
            let statuses = try reader.rowStatuses()
            func item(_ account: AccountDTO) -> AccountRowItem {
                AccountRowItem(
                    id: account.id, name: account.name, currency: account.currency,
                    balance: balances[account.id, default: 0], status: statuses[account.id])
            }
            active = accounts.filter(\.isActive).map(item)
            archived = accounts.filter { !$0.isActive }.map(item)
            errorMessage = nil
        } catch {
            errorMessage = String(localized: "errors.unexpected")
        }
    }
}
