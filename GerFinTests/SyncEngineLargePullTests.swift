import Foundation
import Testing

@testable import GerFin

@MainActor
struct SyncEngineLargePullTests {
    static let pageSize = 500
    static let pageCount = 21

    @Test func largePullAppliesTenThousandTransactions() async throws {
        let api = StubAPIClient(replies: [:])
        let store = try Fixtures.store()
        let engine = SyncEngine(
            store: store, api: api, network: FixedNetworkMonitor(isOnline: true), defaults: Fixtures.syncDefaults(),
            sleep: { _ in throw CancellationError() })
        try Fixtures.seed(store, [Fixtures.category("cat-1")])
        api.setReply(.json(#"[{"baseCurrency":"USD","targetCurrency":"VND","rate":25000}]"#), for: "currencies/rates")

        var pages: [StubAPIClient.Reply] = []
        for index in 0..<Self.pageCount {
            let first = index * Self.pageSize
            let count = index == Self.pageCount - 1 ? 500 : Self.pageSize
            let rows = (first..<first + count).map { Fixtures.transaction("tx-\($0)", amount: -Decimal($0 + 1)) }
            pages.append(
                try SyncEnginePullTests.page(
                    accounts: index == 0 ? [Fixtures.account("acc-1")] : [],
                    transactions: rows, cursor: Int64(index + 1), hasMore: index < Self.pageCount - 1))
        }
        api.setReplies(pages, for: "sync/changes")

        let clock = ContinuousClock()
        let started = clock.now
        await engine.syncNow()
        let total = started.duration(to: clock.now)

        #expect(try store.records(.transaction).count == 10_500)
        #expect(try store.state().cursor == Int64(Self.pageCount))
        #expect(total < .seconds(60))
    }
}
