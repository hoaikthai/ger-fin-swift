import Foundation
import Observation

@MainActor
@Observable
final class AccountListModel {
    private(set) var active: [AccountRowItem] = []
    private(set) var archived: [AccountRowItem] = []
    private(set) var errorMessage: String?

    @ObservationIgnored private let reader: LocalReader
    @ObservationIgnored private var loadedRevision: Int?
    @ObservationIgnored private var isVisible = false

    init(reader: LocalReader) {
        self.reader = reader
    }

    var revision: Int { reader.revision }

    var isEmpty: Bool { active.isEmpty && archived.isEmpty }

    func appear() {
        isVisible = true
        guard loadedRevision != reader.revision else { return }
        reload()
    }

    func disappear() {
        isVisible = false
    }

    func revisionChanged() {
        guard isVisible else { return }
        reload()
    }

    func reload() {
        do {
            let revision = reader.revision
            let accounts = try reader.all(AccountDTO.self).sortedByName()
            let balances = AccountBalances.current(accounts, pending: try reader.pendingEffects())
            let statuses = try reader.rowStatuses()
            func item(_ account: AccountDTO) -> AccountRowItem {
                AccountRowItem(
                    id: account.id, name: account.name, icon: EmojiIcon.account(account), currency: account.currency,
                    balance: balances[account.id, default: 0], status: statuses[account.id])
            }
            active = accounts.filter(\.isActive).map(item)
            archived = accounts.filter { !$0.isActive }.map(item)
            loadedRevision = revision
            errorMessage = nil
        } catch {
            errorMessage = String(localized: "errors.unexpected")
        }
    }
}
