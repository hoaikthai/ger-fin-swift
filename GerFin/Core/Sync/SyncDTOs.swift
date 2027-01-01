import Foundation

/// A row of a synced table as the API sends it in `GET /sync/changes`: relations are ids,
/// with no nested objects or computed fields. A missing `clientModifiedAt` decodes as `nil`.
protocol SyncDTO: Codable, Equatable, Sendable {
    static var entity: SyncEntity { get }
    var id: String { get }
    var clientModifiedAt: Date? { get set }
    /// Stored in `EntityRecord.date` for range reads (transactions only).
    var indexDate: Date { get }
    var recordKeys: RecordKeys? { get }
}

extension SyncDTO {
    var indexDate: Date { .distantPast }
    var recordKeys: RecordKeys? { nil }
}

struct AccountDTO: SyncDTO {
    static let entity = SyncEntity.account
    var id: String
    var name: String
    var currency: String
    var balance: Decimal
    var initialBalance: Decimal? = nil
    var description: String? = nil
    var isActive: Bool = true
    var icon: String? = nil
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
    var icon: String? = nil
    var clientModifiedAt: Date? = nil
}

struct TransactionDTO: SyncDTO {
    static let entity = SyncEntity.transaction
    var id: String
    var type: TransactionType
    /// Signed: income > 0, expense < 0, in the account's currency.
    var amount: Decimal
    var description: String
    var categoryId: String
    var accountId: String
    var transactionDate: Date
    var relatedTransactionId: String? = nil
    var recurringTransactionId: String? = nil
    var clientModifiedAt: Date? = nil
    var isExcludedFromReports: Bool = false
    var eventId: String? = nil

    var indexDate: Date { transactionDate }
    var recordKeys: RecordKeys? { RecordKeys(accountId: accountId, categoryId: categoryId, eventId: eventId) }
    /// One side of a transfer; excluded from cash flow, budgets and spending.
    var isTransferLeg: Bool { relatedTransactionId != nil }
    var countsInReports: Bool { !isTransferLeg && !isExcludedFromReports }
}

extension TransactionDTO {
    private enum CodingKeys: String, CodingKey {
        case id, type, amount, description, categoryId, accountId, transactionDate, relatedTransactionId,
            recurringTransactionId, clientModifiedAt, isExcludedFromReports, eventId
    }

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        type = try container.decode(TransactionType.self, forKey: .type)
        amount = try container.decode(Decimal.self, forKey: .amount)
        description = try container.decode(String.self, forKey: .description)
        categoryId = try container.decode(String.self, forKey: .categoryId)
        accountId = try container.decode(String.self, forKey: .accountId)
        transactionDate = try container.decode(Date.self, forKey: .transactionDate)
        relatedTransactionId = try container.decodeIfPresent(String.self, forKey: .relatedTransactionId)
        recurringTransactionId = try container.decodeIfPresent(String.self, forKey: .recurringTransactionId)
        clientModifiedAt = try container.decodeIfPresent(Date.self, forKey: .clientModifiedAt)
        isExcludedFromReports = try container.decodeIfPresent(Bool.self, forKey: .isExcludedFromReports) ?? false
        eventId = try container.decodeIfPresent(String.self, forKey: .eventId)
    }
}

struct EventDTO: SyncDTO {
    static let entity = SyncEntity.event
    var id: String
    var name: String
    var startDate: Date? = nil
    var endDate: Date? = nil
    var isArchived: Bool = false
    var icon: String? = nil
    var clientModifiedAt: Date? = nil

    init(
        id: String, name: String, startDate: Date? = nil, endDate: Date? = nil, isArchived: Bool = false,
        icon: String? = nil, clientModifiedAt: Date? = nil
    ) {
        self.id = id
        self.name = name
        self.startDate = startDate
        self.endDate = endDate
        self.isArchived = isArchived
        self.icon = icon
        self.clientModifiedAt = clientModifiedAt
    }

    private enum CodingKeys: String, CodingKey {
        case id, name, startDate, endDate, isArchived, icon, clientModifiedAt
    }

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        name = try container.decode(String.self, forKey: .name)
        startDate = try container.decodeIfPresent(Date.self, forKey: .startDate)
        endDate = try container.decodeIfPresent(Date.self, forKey: .endDate)
        isArchived = try container.decodeIfPresent(Bool.self, forKey: .isArchived) ?? false
        icon = try container.decodeIfPresent(String.self, forKey: .icon)
        clientModifiedAt = try container.decodeIfPresent(Date.self, forKey: .clientModifiedAt)
    }
}

struct CategoryRuleDTO: SyncDTO {
    static let entity = SyncEntity.categoryRule
    var id: String
    var keyword: String
    var categoryId: String
    var createdAt: Date? = nil
    var clientModifiedAt: Date? = nil
}

struct PersonDTO: SyncDTO {
    static let entity = SyncEntity.person
    var id: String
    var name: String
    var clientModifiedAt: Date? = nil
}

struct DebtEntryDTO: SyncDTO {
    static let entity = SyncEntity.debtEntry
    var id: String
    var personId: String
    var kind: DebtKind
    var amount: Decimal
    var currency: String
    var entryDate: Date
    var description: String
    var transactionId: String? = nil
    var clientModifiedAt: Date? = nil

    var indexDate: Date { entryDate }
}

struct BudgetDTO: SyncDTO {
    static let entity = SyncEntity.budget
    var id: String
    var seriesId: String
    var categoryId: String? = nil
    var periodType: String
    var periodStart: Date
    var periodEnd: Date
    var amount: Decimal
    var currency: String
    var carriedOver: Decimal = 0
    var rollover: Bool = false
    var isRepeating: Bool = true
    var isActive: Bool = true
    var clientModifiedAt: Date? = nil

    init(
        id: String, seriesId: String, categoryId: String? = nil, periodType: String, periodStart: Date,
        periodEnd: Date, amount: Decimal, currency: String, carriedOver: Decimal = 0, rollover: Bool = false,
        isRepeating: Bool = true, isActive: Bool = true, clientModifiedAt: Date? = nil
    ) {
        self.id = id
        self.seriesId = seriesId
        self.categoryId = categoryId
        self.periodType = periodType
        self.periodStart = periodStart
        self.periodEnd = periodEnd
        self.amount = amount
        self.currency = currency
        self.carriedOver = carriedOver
        self.rollover = rollover
        self.isRepeating = isRepeating
        self.isActive = isActive
        self.clientModifiedAt = clientModifiedAt
    }

    private enum CodingKeys: String, CodingKey {
        case id, seriesId, categoryId, periodType, periodStart, periodEnd, amount, currency, carriedOver, rollover,
            isRepeating, isActive, clientModifiedAt
    }

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        seriesId = try container.decode(String.self, forKey: .seriesId)
        categoryId = try container.decodeIfPresent(String.self, forKey: .categoryId)
        periodType = try container.decode(String.self, forKey: .periodType)
        periodStart = try container.decode(Date.self, forKey: .periodStart)
        periodEnd = try container.decode(Date.self, forKey: .periodEnd)
        amount = try container.decode(Decimal.self, forKey: .amount)
        currency = try container.decode(String.self, forKey: .currency)
        carriedOver = try container.decodeIfPresent(Decimal.self, forKey: .carriedOver) ?? 0
        rollover = try container.decodeIfPresent(Bool.self, forKey: .rollover) ?? false
        isRepeating = try container.decodeIfPresent(Bool.self, forKey: .isRepeating) ?? true
        isActive = try container.decodeIfPresent(Bool.self, forKey: .isActive) ?? true
        clientModifiedAt = try container.decodeIfPresent(Date.self, forKey: .clientModifiedAt)
    }
}

struct RecurringTransactionDTO: SyncDTO {
    static let entity = SyncEntity.recurringTransaction
    var id: String
    var type: TransactionType
    var amount: Decimal
    var description: String
    var categoryId: String
    var accountId: String
    var frequency: String
    var startDate: Date
    var endDate: Date? = nil
    var nextDueDate: Date? = nil
    var isActive: Bool = true
    var clientModifiedAt: Date? = nil
    var isExcludedFromReports: Bool = false
}

extension RecurringTransactionDTO {
    private enum CodingKeys: String, CodingKey {
        case id, type, amount, description, categoryId, accountId, frequency, startDate, endDate, nextDueDate,
            isActive, clientModifiedAt, isExcludedFromReports
    }

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        type = try container.decode(TransactionType.self, forKey: .type)
        amount = try container.decode(Decimal.self, forKey: .amount)
        description = try container.decode(String.self, forKey: .description)
        categoryId = try container.decode(String.self, forKey: .categoryId)
        accountId = try container.decode(String.self, forKey: .accountId)
        frequency = try container.decode(String.self, forKey: .frequency)
        startDate = try container.decode(Date.self, forKey: .startDate)
        endDate = try container.decodeIfPresent(Date.self, forKey: .endDate)
        nextDueDate = try container.decodeIfPresent(Date.self, forKey: .nextDueDate)
        isActive = try container.decodeIfPresent(Bool.self, forKey: .isActive) ?? true
        clientModifiedAt = try container.decodeIfPresent(Date.self, forKey: .clientModifiedAt)
        isExcludedFromReports = try container.decodeIfPresent(Bool.self, forKey: .isExcludedFromReports) ?? false
    }
}

struct UserSettingsDTO: SyncDTO {
    static let entity = SyncEntity.userSettings
    var id: String
    var cashFlowMonths: Int = 3
    var yearOverYearYears: Int = 2
    var baseCurrency: String
    var defaultAccountId: String? = nil
    var hiddenCategoryIds: [String] = []
    var firstWeekday: Int = 0
    var ruleExpenseCategoryId: String? = nil
    var ruleIncomeCategoryId: String? = nil
    var clientModifiedAt: Date? = nil

    init(
        id: String, cashFlowMonths: Int = 3, yearOverYearYears: Int = 2, baseCurrency: String,
        defaultAccountId: String? = nil, hiddenCategoryIds: [String] = [], firstWeekday: Int = 0,
        ruleExpenseCategoryId: String? = nil, ruleIncomeCategoryId: String? = nil, clientModifiedAt: Date? = nil
    ) {
        self.id = id
        self.cashFlowMonths = cashFlowMonths
        self.yearOverYearYears = yearOverYearYears
        self.baseCurrency = baseCurrency
        self.defaultAccountId = defaultAccountId
        self.hiddenCategoryIds = hiddenCategoryIds
        self.firstWeekday = firstWeekday
        self.ruleExpenseCategoryId = ruleExpenseCategoryId
        self.ruleIncomeCategoryId = ruleIncomeCategoryId
        self.clientModifiedAt = clientModifiedAt
    }

    private enum CodingKeys: String, CodingKey {
        case id, cashFlowMonths, yearOverYearYears, baseCurrency, defaultAccountId, hiddenCategoryIds, firstWeekday,
            ruleExpenseCategoryId, ruleIncomeCategoryId, clientModifiedAt
    }

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        cashFlowMonths = try container.decodeIfPresent(Int.self, forKey: .cashFlowMonths) ?? 3
        yearOverYearYears = try container.decodeIfPresent(Int.self, forKey: .yearOverYearYears) ?? 2
        baseCurrency = try container.decode(String.self, forKey: .baseCurrency)
        defaultAccountId = try container.decodeIfPresent(String.self, forKey: .defaultAccountId)
        hiddenCategoryIds = try container.decodeIfPresent([String].self, forKey: .hiddenCategoryIds) ?? []
        firstWeekday = try container.decodeIfPresent(Int.self, forKey: .firstWeekday) ?? 0
        ruleExpenseCategoryId = try container.decodeIfPresent(String.self, forKey: .ruleExpenseCategoryId)
        ruleIncomeCategoryId = try container.decodeIfPresent(String.self, forKey: .ruleIncomeCategoryId)
        clientModifiedAt = try container.decodeIfPresent(Date.self, forKey: .clientModifiedAt)
    }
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
    let keys: RecordKeys?

    init(_ row: some SyncDTO) throws {
        id = row.id
        json = try JSONCoding.makeEncoder().encode(row)
        date = row.indexDate
        keys = row.recordKeys
    }
}
