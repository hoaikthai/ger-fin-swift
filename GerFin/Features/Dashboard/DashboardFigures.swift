import Foundation

/// A computed total; approximate when some amount could not be converted or attributed.
struct Figure: Equatable, Sendable {
    var amount: Decimal = 0
    var isApproximate = false
}

struct CashFlowFigure: Equatable, Sendable {
    var income: Decimal = 0
    /// Negative, like the API's cash flow.
    var expense: Decimal = 0
    var isApproximate = false

    var net: Decimal { income + expense }
}

/// Dashboard totals from synced rows with the API's formulas (design §7).
struct DashboardFigures {
    let accountsById: [String: AccountDTO]
    let baseCurrency: String
    let converter: CurrencyConverter

    init(accounts: [AccountDTO], baseCurrency: String, rates: [String: Double]) {
        accountsById = Dictionary(accounts.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        self.baseCurrency = baseCurrency
        converter = CurrencyConverter(rates: rates)
    }

    /// Σ active account balances plus the effect of transaction changes the pulled balances do not
    /// include yet (design §7.1). Transactions on inactive or deleted accounts do not count, as on the server.
    func netWorth(pending: [PendingEffect]) -> Figure {
        var figure = Figure()
        for account in accountsById.values where account.isActive {
            add(account.balance, from: account.currency, to: &figure)
        }
        for effect in pending {
            if let current = effect.current { addBalanceEffect(of: current, sign: 1, to: &figure) }
            if let base = effect.base { addBalanceEffect(of: base, sign: -1, to: &figure) }
        }
        return figure
    }

    /// Non-transfer income and expense with `start <= date <= end`, in the base currency.
    func cashFlow(_ transactions: [TransactionDTO], from start: Date, through end: Date) -> CashFlowFigure {
        var figure = CashFlowFigure()
        for tx in transactions where tx.countsInReports && tx.transactionDate >= start && tx.transactionDate <= end {
            guard let currency = accountsById[tx.accountId]?.currency,
                let amount = converter.convert(tx.amount, from: currency, to: baseCurrency)
            else {
                figure.isApproximate = true
                continue
            }
            switch tx.type {
            case .income: figure.income += amount
            case .expense: figure.expense += amount
            }
        }
        return figure
    }

    static func overallMonthlyBudget(in budgets: [BudgetDTO], now: Date) -> BudgetDTO? {
        coveringOverall(in: budgets, now: now).first { $0.periodType == BudgetPeriodType.monthly.rawValue }
    }

    static func overallBudget(in budgets: [BudgetDTO], now: Date) -> BudgetDTO? {
        let covering = coveringOverall(in: budgets, now: now)
        if let monthly = covering.first(where: { $0.periodType == BudgetPeriodType.monthly.rawValue }) { return monthly }
        let custom = covering.filter { $0.periodType == BudgetPeriodType.custom.rawValue }
        if let earliest = custom.min(by: { $0.periodEnd < $1.periodEnd }) { return earliest }
        return covering.first { $0.periodType == BudgetPeriodType.yearly.rawValue }
    }

    private static func coveringOverall(in budgets: [BudgetDTO], now: Date) -> [BudgetDTO] {
        budgets.filter {
            $0.categoryId == nil && $0.isActive && $0.periodStart <= now && now < periodEnd(of: $0)
        }
    }

    static func periodEnd(of budget: BudgetDTO) -> Date {
        budget.periodEnd.addingTimeInterval(24 * 60 * 60)
    }

    func progress(
        _ budget: BudgetDTO, transactions: [TransactionDTO], categories: [CategoryDTO],
        templates: [RecurringTransactionDTO] = [], now: Date
    ) -> BudgetProgress {
        let end = Self.periodEnd(of: budget)
        let targets = targetCategoryIds(of: budget, categories: categories)
        var spent: Decimal = 0
        var approximate = false
        for tx in budgetExpenses(budget, transactions: transactions, end: end, targets: targets) {
            guard let amount = budgetAmount(of: tx, in: budget.currency) else {
                approximate = true
                continue
            }
            spent += amount
        }
        var upcoming: Decimal = 0
        for template in templates
        where template.type == .expense && template.isActive && !template.isExcludedFromReports
            && (targets?.contains(template.categoryId) ?? true)
        {
            let count = RecurrenceSchedule.occurrences(of: template, from: budget.periodStart, before: end).count
            guard count > 0 else { continue }
            guard let currency = accountsById[template.accountId]?.currency,
                let amount = converter.convert(abs(template.amount), from: currency, to: budget.currency)
            else {
                approximate = true
                continue
            }
            upcoming += amount * Decimal(count)
        }
        let total = budget.amount + budget.carriedOver
        let left = total - spent
        let perDayBase = left - upcoming
        let daysLeft = max(0, BudgetPeriod.utc.dateComponents([.day], from: BudgetPeriod.utcToday(now), to: end).day ?? 0)
        return BudgetProgress(
            spent: spent, total: total, left: left, currency: budget.currency, daysLeft: daysLeft,
            upcoming: upcoming,
            perDay: perDayBase > 0 && daysLeft > 0 ? perDayBase / Decimal(daysLeft) : nil,
            isOverBudget: spent > total, isApproximate: approximate)
    }

    func dailySpending(
        _ budget: BudgetDTO, transactions: [TransactionDTO], categories: [CategoryDTO]
    ) -> [Date: Decimal] {
        let targets = targetCategoryIds(of: budget, categories: categories)
        let end = Self.periodEnd(of: budget)
        var result: [Date: Decimal] = [:]
        for tx in budgetExpenses(budget, transactions: transactions, end: end, targets: targets) {
            guard let amount = budgetAmount(of: tx, in: budget.currency) else { continue }
            result[BudgetPeriod.utcToday(tx.transactionDate), default: 0] += amount
        }
        return result
    }

    private func budgetExpenses(
        _ budget: BudgetDTO, transactions: [TransactionDTO], end: Date, targets: Set<String>?
    ) -> [TransactionDTO] {
        transactions.filter {
            $0.type == .expense && $0.countsInReports
                && $0.transactionDate >= budget.periodStart && $0.transactionDate < end
                && (targets?.contains($0.categoryId) ?? true)
        }
    }

    private func budgetAmount(of tx: TransactionDTO, in currency: String) -> Decimal? {
        guard let source = accountsById[tx.accountId]?.currency else { return nil }
        return converter.convert(abs(tx.amount), from: source, to: currency)
    }

    private func targetCategoryIds(of budget: BudgetDTO, categories: [CategoryDTO]) -> Set<String>? {
        guard let categoryId = budget.categoryId else { return nil }
        var ids: Set<String> = [categoryId]
        for category in categories where category.parentId == categoryId { ids.insert(category.id) }
        return ids
    }

    private func addBalanceEffect(of tx: TransactionDTO, sign: Decimal, to figure: inout Figure) {
        guard let account = accountsById[tx.accountId], account.isActive else { return }
        add(sign * tx.amount, from: account.currency, to: &figure)
    }

    private func add(_ amount: Decimal, from currency: String, to figure: inout Figure) {
        if let converted = converter.convert(amount, from: currency, to: baseCurrency) {
            figure.amount += converted
        } else {
            figure.isApproximate = true
        }
    }
}
