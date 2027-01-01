import Foundation

@testable import GerFin

/// Builders for synced rows and an in-memory store. Dates default to October 2026.
@MainActor
enum Fixtures {
    static func store() throws -> LocalStore { try LocalStore(inMemory: true) }

    static func syncDefaults(version: Int = SyncEngine.feedVersion) -> UserDefaults {
        let defaults = UserDefaults(suiteName: "GerFinTests.\(UUID().uuidString)")!
        defaults.set(version, forKey: SyncEngine.feedVersionKey)
        return defaults
    }

    static func date(_ iso: String) -> Date {
        JSONCoding.parseDate(iso)!
    }

    static func money(_ text: String) -> Decimal {
        Decimal(string: text)!
    }

    static func account(
        _ id: String = "acc-1", currency: String = "VND", balance: Decimal = 1_000_000,
        initialBalance: Decimal? = nil, isActive: Bool = true, icon: String? = nil
    ) -> AccountDTO {
        AccountDTO(
            id: id, name: "Account \(id)", currency: currency, balance: balance,
            initialBalance: initialBalance, isActive: isActive, icon: icon)
    }

    static func category(
        _ id: String = "cat-1", name: String = "Food", type: String = "expense",
        isDefault: Bool = false, userId: String? = nil, parentId: String? = nil, icon: String? = nil
    ) -> CategoryDTO {
        CategoryDTO(
            id: id, name: name, type: type, isDefault: isDefault, userId: userId, parentId: parentId, icon: icon)
    }

    static func transaction(
        _ id: String = "tx-1", amount: Decimal = -50_000, type: TransactionType? = nil,
        account: String = "acc-1", category: String = "cat-1",
        date: String = "2026-10-05T09:00:00Z", relatedId: String? = nil,
        description: String = "Lunch", eventId: String? = nil
    ) -> TransactionDTO {
        TransactionDTO(
            id: id, type: type ?? (amount < 0 ? .expense : .income), amount: amount, description: description,
            categoryId: category, accountId: account, transactionDate: self.date(date),
            relatedTransactionId: relatedId, eventId: eventId)
    }

    static func event(
        _ id: String = "ev-1", name: String = "Trip", start: String? = nil, end: String? = nil,
        isArchived: Bool = false, icon: String? = nil
    ) -> EventDTO {
        EventDTO(
            id: id, name: name, startDate: start.map { date($0) }, endDate: end.map { date($0) },
            isArchived: isArchived, icon: icon)
    }

    static func person(_ id: String = "p-1", name: String = "Anna") -> PersonDTO {
        PersonDTO(id: id, name: name)
    }

    static func categoryRule(_ id: String = "r-1", keyword: String = "GRAB", categoryId: String = "c-1") -> CategoryRuleDTO {
        CategoryRuleDTO(id: id, keyword: keyword, categoryId: categoryId)
    }

    static func debtEntry(
        _ id: String = "d-1", person: String = "p-1", kind: DebtKind = .lent, amount: Decimal = 50,
        currency: String = "EUR", date: String = "2026-10-05T09:00:00Z", transactionId: String? = nil
    ) -> DebtEntryDTO {
        DebtEntryDTO(
            id: id, personId: person, kind: kind, amount: amount, currency: currency, entryDate: self.date(date),
            description: "", transactionId: transactionId)
    }

    static func recurring(
        _ id: String = "rec-1", amount: Decimal = -50_000, account: String = "acc-1",
        category: String = "cat-1"
    ) -> RecurringTransactionDTO {
        RecurringTransactionDTO(
            id: id, type: amount < 0 ? .expense : .income, amount: amount, description: "Rent",
            categoryId: category, accountId: account, frequency: "monthly",
            startDate: date("2026-10-01T00:00:00Z"))
    }

    static func budget(
        _ id: String = "bud-1", amount: Decimal = 5_000_000, currency: String = "VND",
        periodType: String = "monthly", start: String = "2026-10-01T00:00:00Z",
        end: String = "2026-10-31T00:00:00Z", carriedOver: Decimal = 0, categoryId: String? = nil,
        isRepeating: Bool = true, isActive: Bool = true, seriesId: String? = nil
    ) -> BudgetDTO {
        BudgetDTO(
            id: id, seriesId: seriesId ?? "series-\(id)", categoryId: categoryId, periodType: periodType,
            periodStart: date(start), periodEnd: date(end), amount: amount, currency: currency,
            carriedOver: carriedOver, isRepeating: isRepeating, isActive: isActive)
    }

    static func settings(
        baseCurrency: String = "VND", defaultAccountId: String? = nil,
        hiddenCategoryIds: [String] = [], firstWeekday: Int = 0
    ) -> UserSettingsDTO {
        UserSettingsDTO(
            id: "settings-1", baseCurrency: baseCurrency, defaultAccountId: defaultAccountId,
            hiddenCategoryIds: hiddenCategoryIds, firstWeekday: firstWeekday)
    }

    /// Inserts rows as already-synced server records.
    static func seed(_ store: LocalStore, _ rows: [any SyncDTO]) throws {
        for row in rows {
            store.context.insert(EntityRecord(table: type(of: row).entity, stored: try StoredRow(row), confirmed: true))
        }
        try store.save()
    }
}
