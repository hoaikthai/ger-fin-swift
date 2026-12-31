import Foundation
import Testing

@testable import GerFin

@MainActor
struct RecentShortcutSavesTests {
    private let start = Date(timeIntervalSince1970: 1_800_000_000)

    private func makeDefaults() -> (UserDefaults, String) {
        let name = "RecentShortcutSavesTests.\(UUID().uuidString)"
        return (UserDefaults(suiteName: name)!, name)
    }

    private func entry(
        id: String = "t1", account: String = "a1", type: TransactionType = .expense,
        amount: Decimal = 120_000, at date: Date
    ) -> RecentShortcutSaves.Entry {
        RecentShortcutSaves.Entry(
            transactionId: id, accountId: account, type: type, amount: amount, savedAt: date)
    }

    private func check(
        offset: TimeInterval, account: String = "a1", type: TransactionType = .expense,
        amount: Decimal = 120_000, isLive: @escaping (String) -> Bool = { _ in true }
    ) -> RecentShortcutSaves.Entry? {
        let (defaults, name) = makeDefaults()
        defer { defaults.removePersistentDomain(forName: name) }
        var current = start
        let saves = RecentShortcutSaves(defaults: defaults, now: { current })
        saves.record(entry(at: start))
        current = start.addingTimeInterval(offset)
        return saves.duplicate(accountId: account, type: type, amount: amount, isLive: isLive)
    }

    @Test func sameSaveWithinWindowIsDuplicate() {
        #expect(check(offset: 9 * 60)?.transactionId == "t1")
    }

    @Test func saveAfterWindowIsNotDuplicate() {
        #expect(check(offset: 11 * 60) == nil)
    }

    @Test func differentAmountTypeOrAccountIsNotDuplicate() {
        #expect(check(offset: 60, amount: 130_000) == nil)
        #expect(check(offset: 60, type: .income) == nil)
        #expect(check(offset: 60, account: "a2") == nil)
    }

    @Test func futureDatedSaveIsNotDuplicate() {
        #expect(check(offset: -60 * 60) == nil)
    }

    @Test func futureDatedSaveIsPruned() throws {
        let (defaults, name) = makeDefaults()
        defer { defaults.removePersistentDomain(forName: name) }
        let key = "recent"
        let future = start.addingTimeInterval(60 * 60)
        defaults.set(try JSONEncoder().encode([entry(at: future)]), forKey: key)
        let saves = RecentShortcutSaves(defaults: defaults, key: key, now: { start })
        _ = saves.duplicate(accountId: "a1", type: .expense, amount: 120_000, isLive: { _ in true })
        let stored = try JSONDecoder().decode(
            [RecentShortcutSaves.Entry].self, from: try #require(defaults.data(forKey: key)))
        #expect(stored.isEmpty)
    }

    @Test func deletedTransactionIsNotDuplicate() {
        #expect(check(offset: 60, isLive: { _ in false }) == nil)
    }

    @Test func entriesPersistAcrossInstances() {
        let (defaults, name) = makeDefaults()
        defer { defaults.removePersistentDomain(forName: name) }
        RecentShortcutSaves(defaults: defaults, now: { start }).record(entry(at: start))
        let later = RecentShortcutSaves(
            defaults: defaults, now: { start.addingTimeInterval(60) })
        #expect(
            later.duplicate(accountId: "a1", type: .expense, amount: 120_000, isLive: { _ in true })
                != nil)
    }

    @Test func recordPrunesExpiredEntries() {
        let (defaults, name) = makeDefaults()
        defer { defaults.removePersistentDomain(forName: name) }
        var current = start
        let saves = RecentShortcutSaves(defaults: defaults, now: { current })
        saves.record(entry(id: "old", at: start))
        current = start.addingTimeInterval(1200)
        saves.record(entry(id: "new", account: "a2", at: current))
        let data = defaults.data(forKey: "shortcuts.recentSaves")!
        let stored = try! JSONDecoder().decode([RecentShortcutSaves.Entry].self, from: data)
        #expect(stored.map(\.transactionId) == ["new"])
    }
}
