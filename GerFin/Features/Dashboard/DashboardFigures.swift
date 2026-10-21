import Foundation

/// A computed total; approximate when some amount could not be converted or attributed.
struct Figure: Equatable, Sendable {
    var amount: Double = 0
    var isApproximate = false
}

struct CashFlowFigure: Equatable, Sendable {
    var income: Double = 0
    /// Negative, like the API's cash flow.
    var expense: Double = 0
    var isApproximate = false

    var net: Double { income + expense }
}

struct BudgetLeftFigure: Equatable, Sendable {
    let remaining: Double
    /// `amount + carriedOver`.
    let total: Double
    let currency: String
    let isApproximate: Bool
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
        for tx in transactions where !tx.isTransferLeg && tx.transactionDate >= start && tx.transactionDate <= end {
            guard let currency = accountsById[tx.accountId]?.currency,
                  let amount = converter.convert(tx.amount, from: currency, to: baseCurrency) else {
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

    /// The active overall (no category) monthly budget whose period contains `now`.
    static func overallBudget(in budgets: [BudgetDTO], now: Date) -> BudgetDTO? {
        budgets.first {
            $0.categoryId == nil && $0.periodType == "monthly" && $0.isActive
                && $0.periodStart <= now && now < periodEnd(of: $0)
        }
    }

    /// Exclusive end: the API stores the last day of the period as a UTC date.
    static func periodEnd(of budget: BudgetDTO) -> Date {
        budget.periodEnd.addingTimeInterval(24 * 60 * 60)
    }

    /// `amount + carriedOver − spent`, where spent is the magnitude of non-transfer expenses in the
    /// period, in the budget's currency (the API's `computeSpent`).
    func budgetLeft(_ budget: BudgetDTO, transactions: [TransactionDTO]) -> BudgetLeftFigure {
        let end = Self.periodEnd(of: budget)
        var spent = 0.0
        var approximate = false
        for tx in transactions where tx.type == .expense && !tx.isTransferLeg
            && tx.transactionDate >= budget.periodStart && tx.transactionDate < end {
            guard let currency = accountsById[tx.accountId]?.currency,
                  let amount = converter.convert(abs(tx.amount), from: currency, to: budget.currency) else {
                approximate = true
                continue
            }
            spent += amount
        }
        let total = budget.amount + budget.carriedOver
        return BudgetLeftFigure(remaining: total - spent, total: total, currency: budget.currency, isApproximate: approximate)
    }

    private func addBalanceEffect(of tx: TransactionDTO, sign: Double, to figure: inout Figure) {
        guard let account = accountsById[tx.accountId], account.isActive else { return }
        add(sign * tx.amount, from: account.currency, to: &figure)
    }

    private func add(_ amount: Double, from currency: String, to figure: inout Figure) {
        if let converted = converter.convert(amount, from: currency, to: baseCurrency) {
            figure.amount += converted
        } else {
            figure.isApproximate = true
        }
    }
}
