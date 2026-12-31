import Foundation

@MainActor
final class RecentShortcutSaves {
    struct Entry: Codable, Equatable {
        let transactionId: String
        let accountId: String
        let type: TransactionType
        let amount: Decimal
        let savedAt: Date
    }

    static let window: TimeInterval = 600

    private let defaults: UserDefaults
    private let key: String
    private let now: () -> Date

    init(
        defaults: UserDefaults = .standard,
        key: String = "shortcuts.recentSaves",
        now: @escaping () -> Date = Date.init
    ) {
        self.defaults = defaults
        self.key = key
        self.now = now
    }

    func duplicate(
        accountId: String, type: TransactionType, amount: Decimal, isLive: (String) -> Bool
    ) -> Entry? {
        let recent = load()
        if recent.count != stored().count { save(recent) }
        return recent.last {
            $0.accountId == accountId && $0.type == type && $0.amount == amount
                && isLive($0.transactionId)
        }
    }

    func record(_ entry: Entry) {
        save(load() + [entry])
    }

    private func stored() -> [Entry] {
        guard let data = defaults.data(forKey: key) else { return [] }
        return (try? JSONDecoder().decode([Entry].self, from: data)) ?? []
    }

    private func load() -> [Entry] {
        let current = now()
        let cutoff = current.addingTimeInterval(-Self.window)
        return stored().filter { $0.savedAt >= cutoff && $0.savedAt <= current }
    }

    private func save(_ entries: [Entry]) {
        defaults.set(try? JSONEncoder().encode(entries), forKey: key)
    }
}
