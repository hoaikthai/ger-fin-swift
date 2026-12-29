import Foundation

@MainActor
enum LargeDemoData {
    static let userId = "large-demo-user"
    static let days = 730
    static let minimumTransactionCount = 3_000
    static let accountCount = 10
    static let categoryCount = 60
    static let budgetSeriesCount = 20
    static let recurringCount = 8
    static let eventCount = 6
    static let rates: [String: Double] = ["USD": 1, "VND": 25_000, "EUR": 0.92, "THB": 35]

    static let ratesJSON =
        #"[{"baseCurrency":"USD","targetCurrency":"VND","rate":25000},"#
        + #"{"baseCurrency":"USD","targetCurrency":"EUR","rate":0.92},"#
        + #"{"baseCurrency":"USD","targetCurrency":"THB","rate":35}]"#

    static let emptySyncJSON =
        #"{"changes":{"accounts":[],"categories":[],"transactions":[],"budgets":[],"#
        + #""recurringTransactions":[],"userSettings":[],"events":[]},"deleted":[],"cursor":1,"hasMore":false}"#

    static var stubReplies: [String: StubAPIClient.Reply] {
        var replies = StubAPIClient.demoReplies
        replies["sync/changes"] = .json(emptySyncJSON)
        replies["currencies/rates"] = .json(ratesJSON)
        return replies
    }

    private struct Generator {
        private var state: UInt64

        init(seed: UInt64) {
            state = seed
        }

        mutating func next(_ upperBound: Int) -> Int {
            state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return Int((state >> 33) % UInt64(upperBound))
        }
    }

    private static let currencies = ["VND", "VND", "VND", "VND", "VND", "VND", "USD", "USD", "EUR", "THB"]
    private static let archivedAccounts: Set<Int> = [7, 9]
    private static let expenseGroups = [
        "Food", "Transport", "Home", "Bills", "Shopping", "Health", "Fun", "Travel", "Family", "Education",
    ]
    private static let incomeGroups = ["Salary", "Business", "Investments", "Gifts"]

    static func seed(_ store: LocalStore, now: Date) throws {
        var generator = Generator(seed: 20_261_229)
        let calendar = BudgetPeriod.utc
        let today = calendar.startOfDay(for: now)
        let accounts = makeAccounts()
        let categories = makeCategories()
        let expenseIds = categories.filter { $0.type == "expense" && !$0.isDefault }.map(\.id)
        let incomeIds = categories.filter { $0.type == "income" && !$0.isDefault }.map(\.id)
        let events = makeEvents(today: today, calendar: calendar)
        let liveAccounts = accounts.filter(\.isActive)

        var transactions: [TransactionDTO] = []
        for offset in 0..<days {
            let day = calendar.date(byAdding: .day, value: -offset, to: today) ?? today
            let event = events.first { event in
                guard let start = event.startDate, let end = event.endDate else { return false }
                return day >= start && day <= end
            }
            for index in 0..<(4 + generator.next(5)) {
                let account = offset % 97 == 0 ? accounts[archivedAccounts.first ?? 0] : liveAccounts[generator.next(liveAccounts.count)]
                let date = min(now, day.addingTimeInterval(Double(7 * 3600 + generator.next(14 * 3600))))
                let amount = Decimal(-(generator.next(40) + 1)) * unit(account.currency)
                transactions.append(
                    TransactionDTO(
                        id: "tx-\(offset)-\(index)", type: .expense, amount: amount,
                        description: "Purchase \(offset)-\(index)", categoryId: expenseIds[generator.next(expenseIds.count)],
                        accountId: account.id, transactionDate: date,
                        isExcludedFromReports: generator.next(50) == 0,
                        eventId: event.flatMap { generator.next(2) == 0 ? $0.id : nil }))
            }
            if calendar.component(.day, from: day) == 5 {
                transactions.append(
                    TransactionDTO(
                        id: "tx-\(offset)-salary", type: .income, amount: 450 * unit("VND"),
                        description: "Salary", categoryId: incomeIds[0], accountId: accounts[0].id,
                        transactionDate: min(now, day.addingTimeInterval(9 * 3600))))
            }
            if offset % 9 == 0 {
                transactions.append(
                    TransactionDTO(
                        id: "tx-\(offset)-side", type: .income, amount: Decimal(generator.next(80) + 20) * unit("VND"),
                        description: "Side income", categoryId: incomeIds[generator.next(incomeIds.count)],
                        accountId: accounts[1].id, transactionDate: min(now, day.addingTimeInterval(10 * 3600))))
            }
            if offset % 10 == 0 {
                let date = min(now, day.addingTimeInterval(11 * 3600))
                let amount = Decimal(generator.next(50) + 10) * unit("VND")
                transactions.append(
                    TransactionDTO(
                        id: "tx-\(offset)-out", type: .expense, amount: -amount, description: "Transfer",
                        categoryId: "cat-l-transfer-out", accountId: accounts[0].id, transactionDate: date,
                        relatedTransactionId: "tx-\(offset)-in"))
                transactions.append(
                    TransactionDTO(
                        id: "tx-\(offset)-in", type: .income, amount: amount, description: "Transfer",
                        categoryId: "cat-l-transfer-in", accountId: accounts[2].id, transactionDate: date,
                        relatedTransactionId: "tx-\(offset)-out"))
            }
        }

        try insert(accounts, into: store)
        try insert(categories, into: store)
        try insert(transactions, into: store)
        try insert(makeBudgets(now: now, categoryIds: expenseIds), into: store)
        try insert(makeRecurring(today: today, calendar: calendar, expenseIds: expenseIds, incomeIds: incomeIds), into: store)
        try insert(events, into: store)
        try insert([UserSettingsDTO(id: "settings-large", baseCurrency: "VND", defaultAccountId: accounts[0].id)], into: store)
        try store.setRates(rates)
        let state = try store.state()
        state.cursor = 1
        state.lastSyncedAt = now
        state.ownerUserId = userId
        try store.save()
    }

    private static func insert(_ rows: [some SyncDTO], into store: LocalStore) throws {
        for row in rows {
            store.context.insert(EntityRecord(table: type(of: row).entity, stored: try StoredRow(row), confirmed: false))
        }
    }

    private static func unit(_ currency: String) -> Decimal {
        switch currency {
        case "VND": 10_000
        case "THB": 10
        default: 1
        }
    }

    private static func makeAccounts() -> [AccountDTO] {
        currencies.enumerated().map { index, currency in
            AccountDTO(
                id: "acc-l-\(index)", name: "Wallet \(index + 1)", currency: currency,
                balance: 5_000 * unit(currency), initialBalance: 1_000 * unit(currency),
                isActive: !archivedAccounts.contains(index))
        }
    }

    private static func makeCategories() -> [CategoryDTO] {
        var categories: [CategoryDTO] = [
            CategoryDTO(
                id: "cat-l-transfer-out", name: TransactionRepository.outgoingTransferCategory, type: "expense",
                isDefault: true),
            CategoryDTO(
                id: "cat-l-transfer-in", name: TransactionRepository.incomingTransferCategory, type: "income",
                isDefault: true),
        ]
        for (group, name) in expenseGroups.enumerated() {
            let parentId = "cat-l-e\(group)"
            categories.append(CategoryDTO(id: parentId, name: name, type: "expense", userId: userId))
            for child in 0..<4 {
                categories.append(
                    CategoryDTO(
                        id: "\(parentId)-\(child)", name: "\(name) \(child + 1)", type: "expense", userId: userId,
                        parentId: parentId))
            }
        }
        for (group, name) in incomeGroups.enumerated() {
            let parentId = "cat-l-i\(group)"
            categories.append(CategoryDTO(id: parentId, name: name, type: "income", userId: userId))
            categories.append(
                CategoryDTO(id: "\(parentId)-0", name: "\(name) extra", type: "income", userId: userId, parentId: parentId))
        }
        return categories
    }

    private static func makeEvents(today: Date, calendar: Calendar) -> [EventDTO] {
        (0..<eventCount).map { index in
            let start = calendar.date(byAdding: .day, value: -(20 + index * 110), to: today) ?? today
            return EventDTO(
                id: "ev-l-\(index)", name: "Trip \(index + 1)", startDate: start,
                endDate: calendar.date(byAdding: .day, value: 9, to: start), isArchived: index > 2)
        }
    }

    private static func makeBudgets(now: Date, categoryIds: [String]) -> [BudgetDTO] {
        let month = BudgetPeriod.bounds(.monthly, now: now)
        let year = BudgetPeriod.bounds(.yearly, now: now)
        var budgets: [BudgetDTO] = []
        func monthly(_ series: String, categoryId: String?, amount: Decimal, isActive: Bool = true) {
            for back in 0..<3 {
                let start = BudgetPeriod.utc.date(byAdding: .month, value: -back, to: month.start) ?? month.start
                let next = BudgetPeriod.utc.date(byAdding: .month, value: 1, to: start) ?? start
                budgets.append(
                    BudgetDTO(
                        id: "\(series)-\(back)", seriesId: series, categoryId: categoryId, periodType: "monthly",
                        periodStart: start, periodEnd: BudgetPeriod.utc.date(byAdding: .day, value: -1, to: next) ?? start,
                        amount: amount, currency: "VND", isActive: isActive))
            }
        }
        monthly("bs-l-overall", categoryId: nil, amount: 3_000 * unit("VND"))
        budgets.append(
            BudgetDTO(
                id: "bs-l-year-0", seriesId: "bs-l-year", periodType: "yearly", periodStart: year.start,
                periodEnd: year.end, amount: 36_000 * unit("VND"), currency: "VND"))
        for index in 0..<14 {
            monthly("bs-l-m\(index)", categoryId: categoryIds[index * 2], amount: Decimal(100 + index * 20) * unit("VND"))
        }
        for index in 0..<2 {
            budgets.append(
                BudgetDTO(
                    id: "bs-l-y\(index)-0", seriesId: "bs-l-y\(index)", categoryId: categoryIds[30 + index],
                    periodType: "yearly", periodStart: year.start, periodEnd: year.end, amount: 2_000 * unit("VND"),
                    currency: "VND"))
        }
        for index in 0..<2 {
            monthly("bs-l-ended\(index)", categoryId: categoryIds[35 + index], amount: 200 * unit("VND"), isActive: false)
        }
        return budgets
    }

    private static func makeRecurring(
        today: Date, calendar: Calendar, expenseIds: [String], incomeIds: [String]
    ) -> [RecurringTransactionDTO] {
        let frequencies: [RecurrenceFrequency] = [.monthly, .monthly, .weekly, .monthly, .yearly, .weekly, .monthly, .daily]
        return frequencies.enumerated().map { index, frequency in
            let isIncome = index == 0
            let start = calendar.date(byAdding: .month, value: -(6 + index), to: today) ?? today
            return RecurringTransactionDTO(
                id: "rt-l-\(index)", type: isIncome ? .income : .expense,
                amount: (isIncome ? 1 : -1) * Decimal(50 + index * 10) * unit("VND"),
                description: "Repeating \(index + 1)", categoryId: isIncome ? incomeIds[0] : expenseIds[index * 3],
                accountId: "acc-l-0", frequency: frequency.rawValue, startDate: start,
                nextDueDate: calendar.date(byAdding: .day, value: index + 1, to: today))
        }
    }
}
