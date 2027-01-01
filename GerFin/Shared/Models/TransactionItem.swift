import Foundation

struct AccountBadge: Equatable, Sendable {
    let icon: String
    let name: String
}

struct TransactionItem: Identifiable, Equatable, Sendable {
    let id: String
    let type: TransactionType
    let amount: Decimal
    let description: String
    let categoryName: String?
    let categoryIcon: String?
    let currency: String
    let date: Date
    let status: RowSyncStatus?
    let isTransfer: Bool
    let isRecurring: Bool
    let isExcludedFromReports: Bool
    let accountBadge: AccountBadge?

    var isIncome: Bool { type == .income }

    init(
        id: String, type: TransactionType, amount: Decimal, description: String, categoryName: String?,
        categoryIcon: String? = nil, currency: String, date: Date, status: RowSyncStatus?, isTransfer: Bool, isRecurring: Bool = false,
        isExcludedFromReports: Bool = false, accountBadge: AccountBadge? = nil
    ) {
        self.id = id
        self.type = type
        self.amount = amount
        self.description = description
        self.categoryName = categoryName
        self.categoryIcon = categoryIcon
        self.currency = currency
        self.date = date
        self.status = status
        self.isTransfer = isTransfer
        self.isRecurring = isRecurring
        self.isExcludedFromReports = isExcludedFromReports
        self.accountBadge = accountBadge
    }

    init(
        _ tx: TransactionDTO, labels: CategoryLabels, currencies: [String: String],
        fallbackCurrency: String, status: RowSyncStatus?,
        accountBadge: AccountBadge? = nil
    ) {
        self.init(
            id: tx.id, type: tx.type, amount: tx.amount, description: tx.description,
            categoryName: labels.name(tx.categoryId), categoryIcon: labels.icon(tx.categoryId),
            currency: currencies[tx.accountId] ?? fallbackCurrency,
            date: tx.transactionDate, status: status, isTransfer: tx.relatedTransactionId != nil,
            isRecurring: tx.recurringTransactionId != nil,
            isExcludedFromReports: tx.isExcludedFromReports, accountBadge: accountBadge)
    }

    static let placeholder = TransactionItem(
        id: "placeholder", type: .expense, amount: -100_000,
        description: "Placeholder transaction", categoryName: "Category",
        currency: "VND", date: .now, status: nil, isTransfer: false)
}
