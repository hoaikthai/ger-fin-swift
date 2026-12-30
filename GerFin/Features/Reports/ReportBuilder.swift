import Foundation

enum ReportBuilder {
    static let uncategorizedId = "uncategorized"
    static let otherId = "other"
    static let sliceLimit = 7
    static let moverCount = 3

    private struct Spend {
        let date: Date
        let key: String
        let amount: Decimal
    }

    private struct Label {
        let name: String
        let icon: String?
    }

    static func overview(_ input: ReportInput) -> ReportOverview {
        let byId = Dictionary(input.categories.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        var approximate = false
        let spends: [Spend] = input.transactions.compactMap { tx in
            guard tx.type == input.type, tx.countsInReports else { return nil }
            guard let currency = input.accounts[tx.accountId]?.currency,
                let amount = input.converter.convert(abs(tx.amount), from: currency, to: input.baseCurrency)
            else {
                approximate = true
                return nil
            }
            return Spend(date: tx.transactionDate, key: key(for: tx.categoryId, byId, input), amount: amount)
        }

        func totals(_ range: Range<Date>) -> [String: Decimal] {
            spends.filter { range.contains($0.date) }.reduce(into: [:]) { $0[$1.key, default: 0] += $1.amount }
        }
        func total(_ range: Range<Date>) -> Decimal {
            spends.filter { range.contains($0.date) }.map(\.amount).reduce(0, +)
        }

        let figures = input.period.figureRange(now: input.now, calendar: input.calendar)
        let comparison = input.period.comparisonRange(now: input.now, calendar: input.calendar)
        let current = totals(figures)
        let previous = totals(comparison)
        let grandTotal = current.values.reduce(0, +)
        let labels = Dictionary(
            uniqueKeysWithValues: Set(current.keys).union(previous.keys).map { ($0, label(for: $0, byId, input)) })

        let rows = current.filter { $0.value > 0 }.map { key, amount -> ReportCategoryRow in
            let before = previous[key, default: 0]
            return ReportCategoryRow(
                id: key, name: labels[key]!.name, icon: labels[key]!.icon, total: amount,
                share: (amount / grandTotal).doubleValue,
                change: before == 0 ? nil : ((amount - before) / before).doubleValue, before: before)
        }.sorted { first, second in
            first.total != second.total ? first.total > second.total : first.name < second.name
        }

        let movers = Set(current.keys).union(previous.keys).compactMap { key -> ReportMover? in
            let change = current[key, default: 0] - previous[key, default: 0]
            guard change != 0 else { return nil }
            return ReportMover(id: key, name: labels[key]!.name, icon: labels[key]!.icon, change: change)
        }.sorted { first, second in
            let a = abs(first.change)
            let b = abs(second.change)
            return a != b ? a > b : first.name < second.name
        }

        return ReportOverview(
            total: grandTotal, before: previous.values.reduce(0, +), rows: rows, slices: slices(rows),
            trend: trend(input, total: total), movers: Array(movers.prefix(moverCount)), isApproximate: approximate)
    }

    private static func key(for categoryId: String, _ byId: [String: CategoryDTO], _ input: ReportInput) -> String {
        guard let category = byId[categoryId] else { return uncategorizedId }
        guard input.groupsSubcategories, let parentId = category.parentId, byId[parentId] != nil else {
            return categoryId
        }
        return parentId
    }

    private static func label(for key: String, _ byId: [String: CategoryDTO], _ input: ReportInput) -> Label {
        guard let category = byId[key] else {
            return Label(name: String(localized: "dashboard.spending.uncategorized"), icon: nil)
        }
        var name = category.name
        if !input.groupsSubcategories, let parentId = category.parentId, let parent = byId[parentId] {
            let format = String(localized: "reports.subcategoryName %@ %@")
            name = String(format: format, parent.name, category.name)
        }
        return Label(name: name, icon: EmojiIcon.category(category))
    }

    private static func slices(_ rows: [ReportCategoryRow]) -> [ReportSlice] {
        let single = rows.enumerated().map { ReportSlice(id: $1.id, name: $1.name, total: $1.total, rank: $0) }
        guard rows.count > sliceLimit else { return single }
        let kept = Array(single.prefix(sliceLimit - 1))
        let rest = rows.dropFirst(sliceLimit - 1).map(\.total).reduce(0, +)
        return kept + [ReportSlice(id: otherId, name: String(localized: "reports.other"), total: rest, rank: kept.count)]
    }

    private static func trend(_ input: ReportInput, total: (Range<Date>) -> Decimal) -> ReportTrend {
        let buckets = ReportBuckets.make(for: input.period, size: input.trendSize, calendar: input.calendar)
        let tomorrow = input.calendar.date(byAdding: .day, value: 1, to: input.calendar.startOfDay(for: input.now))!
        func sum(_ range: Range<Date>) -> Decimal {
            guard range.lowerBound < tomorrow else { return 0 }
            return total(range.lowerBound..<min(range.upperBound, tomorrow))
        }
        let lastIndex = buckets.ranges.count - 1
        let bars = buckets.ranges.enumerated().map { index, range in
            ReportBar(
                id: range.lowerBound, range: range, total: sum(range),
                isHighlighted: buckets.highlightsLast && index == lastIndex)
        }
        let elapsed = bars.filter { $0.range.lowerBound < tomorrow }
        let averaged = buckets.highlightsLast ? Array(elapsed.dropLast()) : elapsed
        let average = averaged.isEmpty ? nil : averaged.map(\.total).reduce(0, +) / Decimal(averaged.count)
        var highest: ReportBar?
        if !buckets.highlightsLast {
            for bar in elapsed where bar.total > (highest?.total ?? 0) { highest = bar }
        }
        return ReportTrend(
            unit: buckets.unit, bars: bars, previousYear: buckets.previousYear?.map(sum), average: average,
            highest: highest)
    }
}
