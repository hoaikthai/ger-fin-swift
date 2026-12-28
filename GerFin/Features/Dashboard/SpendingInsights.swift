import Foundation

/// Expense trends computed on the device (design §7.2). Expenses only, transfer legs excluded,
/// magnitudes converted to the base currency at today's rate.
struct SpendingInsights: Equatable, Sendable {
    struct Month: Equatable, Sendable {
        let start: Date
        let total: Decimal
        let isCurrent: Bool
    }

    struct Mover: Equatable, Sendable {
        let category: String
        /// This month to date minus the same days last month.
        let change: Decimal
    }

    struct Projection: Equatable, Sendable {
        let total: Decimal
        let lastMonthTotal: Decimal
        let budget: Decimal?
    }

    static let monthsShown = 6
    static let firstProjectedDay = 6
    static let moverCount = 3

    let monthToDate: Decimal
    let sameDaysLastMonth: Decimal
    /// Oldest first; the last one is the current month to date.
    let months: [Month]
    let movers: [Mover]
    /// `nil` before day `firstProjectedDay` of the month.
    let projection: Projection?
    let isApproximate: Bool

    /// `nil` when last month's comparable spending was zero.
    var changeRatio: Double? {
        sameDaysLastMonth == 0 ? nil : ((monthToDate - sameDaysLastMonth) / sameDaysLastMonth).doubleValue
    }

    var averageOfFullMonths: Decimal {
        let full = months.filter { !$0.isCurrent }
        return full.isEmpty ? 0 : full.map(\.total).reduce(0, +) / Decimal(full.count)
    }

    static func make(
        transactions: [TransactionDTO], categoryNames: [String: String], accounts: [String: AccountDTO],
        baseCurrency: String, converter: CurrencyConverter, overallBudget: Decimal?,
        now: Date, calendar: Calendar
    ) -> SpendingInsights {
        var approximate = false
        let spends: [(date: Date, category: String, amount: Decimal)] = transactions.compactMap { tx in
            guard tx.type == .expense, tx.countsInReports else { return nil }
            guard let currency = accounts[tx.accountId]?.currency,
                let amount = converter.convert(abs(tx.amount), from: currency, to: baseCurrency)
            else {
                approximate = true
                return nil
            }
            return (tx.transactionDate, categoryNames[tx.categoryId] ?? String(localized: "dashboard.spending.uncategorized"), amount)
        }
        func total(_ range: Range<Date>) -> Decimal {
            spends.filter { range.contains($0.date) }.map(\.amount).reduce(0, +)
        }
        func byCategory(_ range: Range<Date>) -> [String: Decimal] {
            spends.filter { range.contains($0.date) }.reduce(into: [:]) { $0[$1.category, default: 0] += $1.amount }
        }

        // Gregorian month arithmetic on valid dates cannot fail.
        let monthStart = calendar.dateInterval(of: .month, for: now)!.start
        let lastMonthStart = calendar.date(byAdding: .month, value: -1, to: monthStart)!
        let day = calendar.component(.day, from: now)
        let daysInMonth = calendar.range(of: .day, in: .month, for: now)!.count
        let daysInLastMonth = calendar.range(of: .day, in: .month, for: lastMonthStart)!.count
        let current = monthStart..<calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now))!
        let comparable = lastMonthStart..<calendar.date(byAdding: .day, value: min(day, daysInLastMonth), to: lastMonthStart)!

        let months = (0..<monthsShown).reversed().map { back -> Month in
            let start = calendar.date(byAdding: .month, value: -back, to: monthStart)!
            let end = back == 0 ? current.upperBound : calendar.date(byAdding: .month, value: 1, to: start)!
            return Month(start: start, total: total(start..<end), isCurrent: back == 0)
        }

        let currentByCategory = byCategory(current)
        let lastByCategory = byCategory(comparable)
        let categories = Set(currentByCategory.keys).union(lastByCategory.keys)
        let changes: [Mover] = categories.map { category in
            Mover(category: category, change: currentByCategory[category, default: 0] - lastByCategory[category, default: 0])
        }
        let movers = changes.filter { $0.change != 0 }.sorted { first, second in
            let a = abs(first.change)
            let b = abs(second.change)
            return a != b ? a > b : first.category < second.category
        }

        let monthToDate = total(current)
        let projection =
            day < firstProjectedDay
            ? nil
            : Projection(
                total: monthToDate / Decimal(day) * Decimal(daysInMonth),
                lastMonthTotal: months[monthsShown - 2].total,
                budget: overallBudget
            )

        return SpendingInsights(
            monthToDate: monthToDate, sameDaysLastMonth: total(comparable), months: months,
            movers: Array(movers.prefix(moverCount)), projection: projection,
            isApproximate: approximate)
    }
}
