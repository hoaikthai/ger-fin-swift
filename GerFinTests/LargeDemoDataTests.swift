import Foundation
import Testing

@testable import GerFin

@MainActor
struct LargeDemoDataTests {
    static let now = Fixtures.date("2026-12-15T12:00:00Z")

    @Test func seedsAHeavyUserSizedDataSet() throws {
        let store = try Fixtures.store()
        try LargeDemoData.seed(store, now: Self.now)
        let reader = LocalReader(store: store)

        let transactions = try reader.all(TransactionDTO.self)
        #expect(transactions.count >= LargeDemoData.minimumTransactionCount)
        #expect(try reader.all(AccountDTO.self).count == LargeDemoData.accountCount)
        #expect(try reader.all(CategoryDTO.self).count == LargeDemoData.categoryCount)
        #expect(Set(try reader.all(BudgetDTO.self).map(\.seriesId)).count == LargeDemoData.budgetSeriesCount)
        #expect(try reader.all(RecurringTransactionDTO.self).count == LargeDemoData.recurringCount)
        #expect(try reader.lastSyncedAt() != nil)
        #expect(try reader.settings()?.baseCurrency == "VND")
        #expect(try !reader.rates().isEmpty)
    }

    @Test func spreadsTransactionsOverTwoYearsUpToNow() throws {
        let store = try Fixtures.store()
        try LargeDemoData.seed(store, now: Self.now)

        let dates = try LocalReader(store: store).all(TransactionDTO.self).map(\.transactionDate)
        let oldest = try #require(dates.min())
        let newest = try #require(dates.max())
        #expect(newest <= Self.now)
        #expect(Self.now.timeIntervalSince(oldest) > 700 * 86_400)
    }

    @Test func pairsTransferLegsAndKeepsEveryReferenceValid() throws {
        let store = try Fixtures.store()
        try LargeDemoData.seed(store, now: Self.now)
        let reader = LocalReader(store: store)

        let transactions = try reader.all(TransactionDTO.self)
        let ids = Set(transactions.map(\.id))
        let accountIds = Set(try reader.all(AccountDTO.self).map(\.id))
        let categoryIds = Set(try reader.all(CategoryDTO.self).map(\.id))
        let eventIds = Set(try reader.events().map(\.id))
        let legs = transactions.filter(\.isTransferLeg)

        #expect(!legs.isEmpty)
        #expect(legs.allSatisfy { ids.contains($0.relatedTransactionId ?? "") })
        #expect(transactions.allSatisfy { accountIds.contains($0.accountId) && categoryIds.contains($0.categoryId) })
        #expect(transactions.compactMap(\.eventId).allSatisfy { eventIds.contains($0) })
        #expect(transactions.contains { $0.eventId != nil })
    }

    @Test func isTheSameForTheSameDay() throws {
        let first = try Fixtures.store()
        let second = try Fixtures.store()
        try LargeDemoData.seed(first, now: Self.now)
        try LargeDemoData.seed(second, now: Self.now)

        #expect(try LocalReader(store: first).all(TransactionDTO.self) == LocalReader(store: second).all(TransactionDTO.self))
    }

    @Test func largeDataArgumentSeedsTheLargeSetWithAnEmptySyncFeed() async throws {
        let environment = AppEnvironment.make(
            arguments: [
                AppEnvironment.stubLaunchArgument,
                AppEnvironment.signedInLaunchArgument,
                AppEnvironment.largeDataLaunchArgument,
            ], info: [:])

        let before = try environment.reader.all(TransactionDTO.self).count
        await environment.engine.syncNow()

        #expect(before >= LargeDemoData.minimumTransactionCount)
        #expect(try environment.reader.all(TransactionDTO.self).count == before)
        #expect(try environment.store.record(.transaction, id: "t1") == nil)
    }
}
