import Foundation
import SwiftUI
import Testing

@testable import GerFin

@MainActor
@Suite(.serialized)
struct ScreenTimingTests {
    static let runs = 7
    static let limit: Duration = .seconds(10)

    private static func environment(offline: Bool = true) -> AppEnvironment {
        var arguments = [
            AppEnvironment.stubLaunchArgument, AppEnvironment.signedInLaunchArgument,
            AppEnvironment.largeDataLaunchArgument,
        ]
        if offline { arguments.append(AppEnvironment.offlineLaunchArgument) }
        return AppEnvironment.make(arguments: arguments, info: [:])
    }

    @discardableResult
    private static func time(_ name: String, runs: Int = runs, _ work: () throws -> Void) rethrows -> Duration {
        let clock = ContinuousClock()
        var samples: [Duration] = []
        for _ in 0..<runs {
            let started = clock.now
            try work()
            samples.append(started.duration(to: clock.now))
        }
        samples.sort()
        let median = samples[samples.count / 2]
        let range = "min=\(milliseconds(samples[0])) max=\(milliseconds(samples[samples.count - 1]))"
        print("PERF \(name) median=\(milliseconds(median)) \(range) runs=\(runs)")
        return median
    }

    private static func milliseconds(_ duration: Duration) -> String {
        String(format: "%.2fms", Double(duration.components.attoseconds) / 1e15 + Double(duration.components.seconds) * 1000)
    }

    @Test func seedingTheLargeSet() throws {
        let median = try Self.time("seed.largeData", runs: 3) {
            try LargeDemoData.seed(try LocalStore(inMemory: true), now: .now)
        }
        #expect(median < Self.limit)
    }

    @Test func readerQueries() throws {
        let environment = Self.environment()
        let reader = environment.reader
        let count = try reader.all(TransactionDTO.self).count
        print("PERF data transactions=\(count)")
        let start = Calendar.current.date(byAdding: .day, value: -TransactionFormModel.usageWindowDays, to: .now) ?? .now
        let category = try #require(try reader.all(CategoryDTO.self).first { $0.parentId != nil })
        let medians = try [
            Self.time("reader.allTransactions") { _ = try reader.all(TransactionDTO.self) },
            Self.time("reader.fetchTransactionRecordsOnly") { _ = try environment.store.records(.transaction) },
            Self.time("reader.transactions90Days") { _ = try reader.transactions(from: start, to: .distantFuture) },
            Self.time("reader.transactionsEventId") { _ = try reader.transactions(eventId: "ev-l-0") },
            Self.time("reader.categoryUsage") { _ = try reader.categoryUsage(categoryId: category.id) },
            Self.time("reader.transactionCountAccount") { _ = try reader.transactionCount(accountId: "acc-l-0") },
            Self.time("reader.rowStatuses") { _ = try reader.rowStatuses() },
            Self.time("reader.pendingEffects") { _ = try reader.pendingEffects() },
            Self.time("reader.appCalendar") { _ = reader.appCalendar() },
        ]
        #expect(medians.allSatisfy { $0 < Self.limit })
    }

    @Test func screenLoads() throws {
        let environment = Self.environment()
        let reader = environment.reader
        let dashboard = DashboardViewModel(
            reader: reader, engine: environment.engine)
        let transactions = TransactionListModel(reader: reader, repository: environment.transactions)
        let budgets = BudgetListModel(reader: reader)
        let accounts = AccountListModel(reader: reader)
        let overall = BudgetDetailModel(reader: reader, seriesId: "bs-l-overall")
        let yearly = BudgetDetailModel(reader: reader, seriesId: "bs-l-year")
        let event = EventDetailModel(eventId: "ev-l-0", reader: reader)
        let reports = ReportsModel(reader: reader, defaults: UserDefaults(suiteName: "ScreenTimingTests.reports")!)
        let yearlyReports = ReportsModel(reader: reader, defaults: UserDefaults(suiteName: "ScreenTimingTests.reports")!)
        yearlyReports.select(.current(.year, now: yearlyReports.now, calendar: yearlyReports.calendar))
        reports.load()
        let firstRow = try #require(reports.overview?.rows.first)
        let reportCategory = ReportCategoryModel(reader: reader, selection: reports.selection(for: firstRow.id))
        let medians = [
            Self.time("screen.dashboard.reload") { dashboard.reload() },
            Self.time("screen.transactionList.reload") { transactions.reload() },
            Self.time("screen.budgetList.load") { budgets.load() },
            Self.time("screen.accountList.reload") { accounts.reload() },
            Self.time("screen.budgetDetail.monthly.load") { overall.load() },
            Self.time("screen.budgetDetail.yearly.load") { yearly.load() },
            Self.time("screen.eventDetail.load") { event.load() },
            Self.time("screen.reports.load") { reports.load() },
            Self.time("screen.reports.year.load") { yearlyReports.load() },
            Self.time("screen.reportCategory.load") { reportCategory.load() },
            Self.time("sheet.newTransaction.load") {
                TransactionSheetModel(
                    route: .new(.expense), reader: reader, repository: environment.transactions,
                    recurring: environment.recurring
                ).load()
            },
        ]
        #expect(dashboard.errorMessage == nil)
        #expect(!transactions.sections.isEmpty)
        #expect(!budgets.sections.isEmpty)
        #expect(overall.forecast != nil)
        #expect(reports.overview != nil)
        #expect(yearlyReports.overview != nil)
        #expect(reportCategory.detail != nil)
        #expect(medians.allSatisfy { $0 < Self.limit })
    }

    @Test func tabBodyRebuild() {
        let environment = Self.environment()
        let medians = [
            Self.time("tabs.mainTabViewBody", runs: 25) {
                _ = MainTabView(environment: environment, signIn: {}).body
            },
            Self.time("tabs.rootViewBody", runs: 25) {
                _ = RootView(environment: environment).body
            },
        ]
        #expect(medians.allSatisfy { $0 < Self.limit })
    }

    @Test func savingOneTransactionReloadsEveryLiveTab() throws {
        let environment = Self.environment()
        let reader = environment.reader
        let dashboard = DashboardViewModel(
            reader: reader, engine: environment.engine)
        let transactions = TransactionListModel(reader: reader, repository: environment.transactions)
        let budgets = BudgetListModel(reader: reader)
        let accounts = AccountListModel(reader: reader)
        let category = try #require(try reader.all(CategoryDTO.self).first { $0.type == "expense" && !$0.isDefault })
        var index = 0
        let median = try Self.time("save.oneTransaction.plusTabReloads") {
            index += 1
            try environment.transactions.create(
                type: .expense, amount: -10_000, description: "Perf \(index)", categoryId: category.id,
                accountId: "acc-l-0", date: .now)
            _ = reader.appCalendar()
            dashboard.reload()
            transactions.reload()
            budgets.load()
            accounts.reload()
        }
        let writeOnly = try Self.time("save.oneTransaction.writeOnly") {
            index += 1
            try environment.transactions.create(
                type: .expense, amount: -10_000, description: "Perf \(index)", categoryId: category.id,
                accountId: "acc-l-0", date: .now)
        }
        #expect(median < Self.limit)
        #expect(writeOnly < Self.limit)
    }

    @Test func syncPullsOnTheMainActor() async throws {
        let environment = Self.environment(offline: false)
        let clock = ContinuousClock()
        var samples: [Duration] = []
        let revision = environment.reader.revision
        for _ in 0..<5 {
            let started = clock.now
            await environment.engine.syncNow()
            samples.append(started.duration(to: clock.now))
        }
        print("PERF sync.pull.emptyPage samples=\(samples.map(Self.milliseconds)) saves=\(environment.reader.revision - revision)")

        try environment.store.state().needsFullPull = true
        try environment.store.save()
        let started = clock.now
        await environment.engine.syncNow()
        let full = started.duration(to: clock.now)
        print("PERF sync.pull.fullEmptyFeed once=\(Self.milliseconds(full))")

        #expect(try environment.reader.all(TransactionDTO.self).count >= LargeDemoData.minimumTransactionCount)
        #expect(full < Self.limit)
    }
}
