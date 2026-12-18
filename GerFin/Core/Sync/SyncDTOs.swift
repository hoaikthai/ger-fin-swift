import Foundation

/// A row of a synced table as the API sends it in `GET /sync/changes`: relations are ids,
/// with no nested objects or computed fields. A missing `clientModifiedAt` decodes as `nil`.
protocol SyncDTO: Codable, Equatable, Sendable {
    static var entity: SyncEntity { get }
    var id: String { get }
    var clientModifiedAt: Date? { get set }
    /// Stored in `EntityRecord.date` for range reads (transactions only).
    var indexDate: Date { get }
}

extension SyncDTO {
    var indexDate: Date { .distantPast }
}

struct AccountDTO: SyncDTO {
    static let entity = SyncEntity.account
    var id: String
    var name: String
    var currency: String
    var balance: Double
    var initialBalance: Double? = nil
    var description: String? = nil
    var isActive: Bool = true
    var clientModifiedAt: Date? = nil
}

struct CategoryDTO: SyncDTO {
    static let entity = SyncEntity.category
    var id: String
    var name: String
    var type: String
    var isDefault: Bool = false
    var userId: String? = nil
    var parentId: String? = nil
    var clientModifiedAt: Date? = nil
}

struct TransactionDTO: SyncDTO {
    static let entity = SyncEntity.transaction
    var id: String
    var type: TransactionType
    /// Signed: income > 0, expense < 0, in the account's currency.
    var amount: Double
    var description: String
    var categoryId: String
    var accountId: String
    var transactionDate: Date
    var relatedTransactionId: String? = nil
    var recurringTransactionId: String? = nil
    var clientModifiedAt: Date? = nil

    var indexDate: Date { transactionDate }
    /// One side of a transfer; excluded from cash flow, budgets and spending.
    var isTransferLeg: Bool { relatedTransactionId != nil }
}

struct BudgetDTO: SyncDTO {
    static let entity = SyncEntity.budget
    var id: String
    var seriesId: String
    var categoryId: String? = nil
    var periodType: String
    var periodStart: Date
    var periodEnd: Date
    var amount: Double
    var currency: String
    var carriedOver: Double = 0
    var rollover: Bool = false
    var isActive: Bool = true
    var clientModifiedAt: Date? = nil
}

struct RecurringTransactionDTO: SyncDTO {
    static let entity = SyncEntity.recurringTransaction
    var id: String
    var type: TransactionType
    var amount: Double
    var description: String
    var categoryId: String
    var accountId: String
    var frequency: String
    var startDate: Date
    var endDate: Date? = nil
    var nextDueDate: Date? = nil
    var isActive: Bool = true
    var clientModifiedAt: Date? = nil
}

struct UserSettingsDTO: SyncDTO {
    static let entity = SyncEntity.userSettings
    var id: String
    var cashFlowMonths: Int = 3
    var yearOverYearYears: Int = 2
    var baseCurrency: String
    var defaultAccountId: String? = nil
    var clientModifiedAt: Date? = nil
}

/// `GET /currencies/rates` row; rates are USD-based (`baseCurrency == "USD"`).
struct ExchangeRateDTO: Decodable, Equatable, Sendable {
    let baseCurrency: String
    let targetCurrency: String
    let rate: Double
}

/// A row ready to store: id, canonical JSON, and the indexed date.
struct StoredRow: Equatable, Sendable {
    let id: String
    let json: Data
    let date: Date

    init(_ row: some SyncDTO) throws {
        id = row.id
        json = try JSONCoding.makeEncoder().encode(row)
        date = row.indexDate
    }
}
