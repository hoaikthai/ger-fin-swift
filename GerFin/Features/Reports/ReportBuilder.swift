import Foundation

enum ReportBuilder {
    static let uncategorizedId = "uncategorized"
    static let otherId = "other"
    static let sliceLimit = 7
    static let moverCount = 3

    static let largestCount = 4

    private struct Spend {
        let transaction: TransactionDTO
        let key: String
        let amount: Decimal

        var date: Date { transaction.transactionDate }
    }

    private struct Label {
        let name: String
        let icon: String?
    }

    private struct Figures {
        let byId: [String: CategoryDTO]
        let spends: [Spend]
        let isApproximate: Bool
        let figureRange: Range<Date>
        let current: [String: Decimal]
        let previous: [String: Decimal]
        let labels: [String: Label]

        var grandTotal: Decimal { current.values.reduce(0, +) }
    }

    static func overview(_ input: ReportInput) -> ReportOverview {
        let figures = figures(input)
        let rows = figures.current.keys.compactMap { row(for: $0, figures) }.sorted(by: ranksBefore)
        let keys = Set(figures.current.keys).union(figures.previous.keys)
        let movers = keys.compactMap { key -> ReportMover? in
            let change = figures.current[key, default: 0] - figures.previous[key, default: 0]
            guard change != 0 else { return nil }
            return ReportMover(id: key, name: figures.labels[key]!.name, icon: figures.labels[key]!.icon, change: change)
        }.sorted { first, second in
            let a = abs(first.change)
            let b = abs(second.change)
            return a != b ? a > b : first.name < second.name
        }

        return ReportOverview(
            total: figures.grandTotal, before: figures.previous.values.reduce(0, +), rows: rows, slices: slices(rows),
            trend: trend(input, size: input.trendSize, spends: figures.spends), movers: Array(movers.prefix(moverCount)),
            isApproximate: figures.isApproximate)
    }

    static func detail(_ input: ReportInput, key: String) -> ReportCategoryDetail? {
        let figures = figures(input)
        guard let row = row(for: key, figures) else { return nil }
        let own = figures.spends.filter { $0.key == key }
        let listed = own.filter { figures.figureRange.contains($0.date) }
        let size: TrendSize = input.period.kind == .month ? .long : input.trendSize
        return ReportCategoryDetail(
            row: row, count: listed.count,
            subcategories: input.groupsSubcategories ? subcategoryRows(key, own, row, figures, input) : [],
            trend: trend(input, size: size, spends: own),
            largest: Array(
                listed.sorted { first, second in
                    first.amount != second.amount ? first.amount > second.amount : first.date > second.date
                }.prefix(largestCount).map(\.transaction)),
            all: listed.sorted { $0.date > $1.date }.map(\.transaction))
    }

    private static func figures(_ input: ReportInput) -> Figures {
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
            return Spend(transaction: tx, key: key(for: tx.categoryId, byId, input), amount: amount)
        }
        let figureRange = input.period.figureRange(now: input.now, calendar: input.calendar)
        let comparison = input.period.comparisonRange(now: input.now, calendar: input.calendar)
        let current = totals(spends, in: figureRange)
        let previous = totals(spends, in: comparison)
        let labels = Dictionary(
            uniqueKeysWithValues: Set(current.keys).union(previous.keys).map { ($0, label(for: $0, byId, input)) })
        return Figures(
            byId: byId, spends: spends, isApproximate: approximate, figureRange: figureRange, current: current,
            previous: previous, labels: labels)
    }

    private static func totals(_ spends: [Spend], in range: Range<Date>) -> [String: Decimal] {
        spends.filter { range.contains($0.date) }.reduce(into: [:]) { $0[$1.key, default: 0] += $1.amount }
    }

    private static func row(for key: String, _ figures: Figures) -> ReportCategoryRow? {
        guard let amount = figures.current[key], amount > 0, let label = figures.labels[key] else { return nil }
        return makeRow(
            id: key, label: label, amount: amount, before: figures.previous[key, default: 0], of: figures.grandTotal)
    }

    private static func makeRow(id: String, label: Label, amount: Decimal, before: Decimal, of total: Decimal)
        -> ReportCategoryRow
    {
        ReportCategoryRow(
            id: id, name: label.name, icon: label.icon, total: amount, share: (amount / total).doubleValue,
            change: before == 0 ? nil : ((amount - before) / before).doubleValue, before: before)
    }

    private static func ranksBefore(_ first: ReportCategoryRow, _ second: ReportCategoryRow) -> Bool {
        first.total != second.total ? first.total > second.total : first.name < second.name
    }

    private static func subcategoryRows(
        _ key: String, _ own: [Spend], _ parent: ReportCategoryRow, _ figures: Figures, _ input: ReportInput
    ) -> [ReportCategoryRow] {
        guard let category = figures.byId[key] else { return [] }
        let comparison = input.period.comparisonRange(now: input.now, calendar: input.calendar)
        func split(_ range: Range<Date>) -> [String: Decimal] {
            own.filter { range.contains($0.date) }.reduce(into: [:]) { $0[$1.transaction.categoryId, default: 0] += $1.amount }
        }
        let current = split(figures.figureRange)
        let previous = split(comparison)
        guard current.contains(where: { $0.key != key && $0.value > 0 }) else { return [] }
        return current.compactMap { id, amount -> ReportCategoryRow? in
            guard amount > 0 else { return nil }
            let label =
                id == key
                ? Label(
                    name: String(format: String(localized: "reports.detail.ownTransactions %@"), category.name),
                    icon: EmojiIcon.category(category))
                : label(for: id, figures.byId, input)
            return makeRow(id: id, label: label, amount: amount, before: previous[id, default: 0], of: parent.total)
        }.sorted(by: ranksBefore)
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

    private static func trend(_ input: ReportInput, size: TrendSize, spends: [Spend]) -> ReportTrend {
        let buckets = ReportBuckets.make(for: input.period, size: size, calendar: input.calendar)
        let tomorrow = input.calendar.date(byAdding: .day, value: 1, to: input.calendar.startOfDay(for: input.now))!
        func sum(_ range: Range<Date>) -> Decimal {
            guard range.lowerBound < tomorrow else { return 0 }
            let clipped = range.lowerBound..<min(range.upperBound, tomorrow)
            return spends.filter { clipped.contains($0.date) }.map(\.amount).reduce(0, +)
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
