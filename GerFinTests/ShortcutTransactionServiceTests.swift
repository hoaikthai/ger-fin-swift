import Foundation
import Testing

@testable import GerFin

@MainActor
final class ShortcutTransactionServiceTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private let suiteName = "ShortcutTransactionServiceTests.\(UUID().uuidString)"
    private let defaults: UserDefaults
    private let store: LocalStore

    init() throws {
        defaults = UserDefaults(suiteName: suiteName)!
        store = try Fixtures.store()
        try Fixtures.seed(
            store,
            [
                Fixtures.account("acc-1", currency: "VND"),
                Fixtures.account("acc-off", currency: "VND", isActive: false),
                Fixtures.category("food", name: "Food", type: "expense"),
                Fixtures.category("coffee", name: "Coffee", type: "expense"),
                Fixtures.category("salary", name: "Salary", type: "income"),
                Fixtures.category("fallback-expense", name: "Other expense", type: "expense"),
                Fixtures.category("fallback-income", name: "Other income", type: "income"),
                Fixtures.categoryRule("r-1", keyword: "HIGHLANDS", categoryId: "coffee"),
            ])
        try store.setRates(["USD": 1, "VND": 25000])
    }

    deinit {
        UserDefaults().removePersistentDomain(forName: suiteName)
    }

    private func service(signedIn: Bool = true) throws -> ShortcutTransactionService {
        if try LocalReader(store: store).settings() == nil { try seedSettings() }
        return ShortcutTransactionService(
            reader: LocalReader(store: store),
            transactions: TransactionRepository(store: store, writer: ChangeWriter(store: store)),
            recent: RecentShortcutSaves(defaults: defaults, now: { [now] in now }),
            isSignedIn: { signedIn },
            now: { [now] in now })
    }

    private func applePay(
        _ amount: String = "120.000 ₫", merchant: String? = "HIGHLANDS", account: String = "acc-1",
        category: String? = nil
    ) -> ShortcutRequest {
        ShortcutRequest(
            source: .applePay(amountText: amount, merchant: merchant), accountId: account, categoryId: category)
    }

    private func notification(_ text: String, category: String? = nil) -> ShortcutRequest {
        ShortcutRequest(source: .notification(text: text), accountId: "acc-1", categoryId: category)
    }

    private func added(_ outcome: ShortcutOutcome) -> (TransactionDTO, String, ParsedAmount?)? {
        guard case .added(let row, let name, let original) = outcome else { return nil }
        return (row, name, original)
    }

    private func seedSettings(
        expense: String? = "fallback-expense", income: String? = "fallback-income", hidden: [String] = []
    ) throws {
        var settings = Fixtures.settings(hiddenCategoryIds: hidden)
        settings.ruleExpenseCategoryId = expense
        settings.ruleIncomeCategoryId = income
        try Fixtures.seed(store, [settings])
    }

    private func transactions() throws -> [TransactionDTO] {
        try LocalReader(store: store).all(TransactionDTO.self)
    }

    @Test func signedOutSavesNothing() throws {
        #expect(throws: ShortcutError.signedOut) { try self.service(signedIn: false).add(self.applePay()) }
        #expect(try store.changes().isEmpty)
        #expect(try transactions().isEmpty)
    }

    @Test func inactiveOrMissingAccountFails() throws {
        #expect(throws: ShortcutError.accountUnavailable) { try self.service().add(self.applePay(account: "acc-off")) }
        #expect(throws: ShortcutError.accountUnavailable) { try self.service().add(self.applePay(account: "nope")) }
        #expect(try store.changes().isEmpty)
    }

    @Test func explicitCategoryWinsOverRule() throws {
        let outcome = try #require(added(try service().add(applePay(category: "food"))))
        #expect(outcome.0.categoryId == "food")
        #expect(outcome.1 == "Food")
    }

    @Test func explicitIncomeCategoryOnApplePayFails() throws {
        #expect(throws: ShortcutError.categoryTypeMismatch) { try self.service().add(self.applePay(category: "salary")) }
        #expect(try store.changes().isEmpty)
    }

    @Test func explicitDeletedOrHiddenCategoryFails() throws {
        try seedSettings(hidden: ["food"])
        #expect(throws: ShortcutError.noCategory) { try self.service().add(self.applePay(category: "gone")) }
        #expect(throws: ShortcutError.noCategory) { try self.service().add(self.applePay(category: "food")) }
        #expect(try transactions().isEmpty)
    }

    @Test func matchingRuleChoosesCategory() throws {
        let outcome = try #require(added(try service().add(applePay())))
        #expect(outcome.0.categoryId == "coffee")
        #expect(outcome.1 == "Coffee")
    }

    @Test func noRuleUsesFallback() throws {
        let outcome = try #require(added(try service().add(applePay(merchant: "CIRCLE K"))))
        #expect(outcome.0.categoryId == "fallback-expense")
        let income = try #require(added(try service().add(notification("Credit +5,000,000 VND salary"))))
        #expect(income.0.categoryId == "fallback-income")
    }

    @Test func noFallbackFails() throws {
        try seedSettings(expense: nil)
        #expect(throws: ShortcutError.noCategory) { try self.service().add(self.applePay(merchant: "CIRCLE K")) }
        #expect(try store.changes().isEmpty)
    }

    @Test func deletedFallbackFails() throws {
        try seedSettings(expense: "gone")
        #expect(throws: ShortcutError.noCategory) { try self.service().add(self.applePay(merchant: "CIRCLE K")) }
        #expect(try transactions().isEmpty)
    }

    @Test func hiddenFallbackFails() throws {
        try seedSettings(hidden: ["fallback-expense"])
        #expect(throws: ShortcutError.noCategory) { try self.service().add(self.applePay(merchant: "CIRCLE K")) }
        #expect(try transactions().isEmpty)
    }

    @Test func systemCategoryFallbackFails() throws {
        try Fixtures.seed(
            store,
            [
                Fixtures.category(
                    "transfer-out", name: TransactionRepository.outgoingTransferCategory, isDefault: true)
            ])
        try seedSettings(expense: "transfer-out")
        #expect(throws: ShortcutError.noCategory) { try self.service().add(self.applePay(merchant: "CIRCLE K")) }
        #expect(try transactions().isEmpty)
    }

    @Test func ruleOnDebtCategoryUsesFallback() throws {
        try Fixtures.seed(
            store,
            [
                Fixtures.category("loan", name: DebtKind.lent.categoryName, isDefault: true),
                Fixtures.categoryRule("r-loan", keyword: "CIRCLE K", categoryId: "loan"),
            ])
        let outcome = try #require(added(try service().add(applePay(merchant: "CIRCLE K"))))
        #expect(outcome.0.categoryId == "fallback-expense")
    }

    @Test func explicitTransferCategoryFails() throws {
        try Fixtures.seed(
            store,
            [
                Fixtures.category(
                    "transfer-out", name: TransactionRepository.outgoingTransferCategory, isDefault: true)
            ])
        #expect(throws: ShortcutError.noCategory) { try self.service().add(self.applePay(category: "transfer-out")) }
        #expect(try transactions().isEmpty)
    }

    @Test func fallbackOfOtherTypeFails() throws {
        try seedSettings(expense: "salary")
        #expect(throws: ShortcutError.noCategory) { try self.service().add(self.applePay(merchant: "CIRCLE K")) }
    }

    @Test func applePayUsesMerchantDescription() throws {
        let outcome = try #require(added(try service().add(applePay())))
        #expect(outcome.0.description == "HIGHLANDS")
        #expect(outcome.0.type == .expense)
        #expect(outcome.0.amount == -120_000)
        #expect(outcome.0.accountId == "acc-1")
        #expect(outcome.2 == nil)
        let unnamed = try #require(added(try service().add(applePay("50.000 ₫", merchant: nil))))
        #expect(unnamed.0.description == String(localized: "shortcuts.applePay.defaultDescription"))
        let blank = try #require(added(try service().add(applePay("60.000 ₫", merchant: "   "))))
        #expect(blank.0.description == String(localized: "shortcuts.applePay.defaultDescription"))
    }

    @Test func notificationUsesCollapsedText() throws {
        let outcome = try #require(added(try service().add(notification("Debit  -120,000 VND\n\nat   HIGHLANDS"))))
        #expect(outcome.0.description == "Debit -120,000 VND at HIGHLANDS")
        #expect(outcome.0.type == .expense)
        #expect(outcome.0.amount == -120_000)
        #expect(outcome.0.categoryId == "coffee")
        let long = "Debit -80,000 VND " + String(repeating: "x", count: 300)
        let trimmed = try #require(added(try service().add(notification(long))))
        #expect(trimmed.0.description.count == 255)
        #expect(long.hasPrefix(trimmed.0.description))
    }

    @Test func notificationFailuresMapToErrors() throws {
        #expect(throws: ShortcutError.noAmount) { try self.service().add(self.notification("Debit at HIGHLANDS")) }
        #expect(throws: ShortcutError.severalAmounts) {
            try self.service().add(self.notification("Debit 120,000 VND and 50,000 VND"))
        }
        #expect(throws: ShortcutError.noDirection) { try self.service().add(self.notification("120,000 VND HIGHLANDS")) }
        #expect(throws: ShortcutError.conflictingDirection) {
            try self.service().add(self.notification("Debit credit 120,000 VND"))
        }
        #expect(throws: ShortcutError.noAmount) { try self.service().add(self.applePay("free")) }
        #expect(try store.changes().isEmpty)
    }

    @Test func convertsForeignAmount() throws {
        let outcome = try #require(added(try service().add(applePay("$12.50", merchant: "APPLE.COM"))))
        #expect(outcome.0.amount == -312_500)
        #expect(outcome.0.description == "APPLE.COM · 12.50 USD")
        #expect(outcome.2 == ParsedAmount(amount: Decimal(string: "12.50")!, currency: "USD"))
        let base = String(repeating: "m", count: 300)
        let long = try #require(added(try service().add(applePay("$13.00", merchant: base))))
        #expect(long.0.description.count == 255)
        #expect(long.0.description.hasSuffix(" · 13.00 USD"))
    }

    @Test func roundsConvertedAmountToAccountPrecision() throws {
        let outcome = try #require(added(try service().add(applePay("$0.33", merchant: "APP"))))
        #expect(outcome.0.amount == -8_250)
        try Fixtures.seed(store, [Fixtures.account("acc-usd", currency: "USD")])
        let usd = try service().add(
            ShortcutRequest(
                source: .applePay(amountText: "10.000 ₫", merchant: "PHO"), accountId: "acc-usd", categoryId: nil))
        let row = try #require(added(usd))
        #expect(row.0.amount == Decimal(string: "-0.4")!)
        #expect(row.0.description == "PHO · 10000 VND")
    }

    @Test func missingRateFails() throws {
        #expect(throws: ShortcutError.missingRate("EUR")) {
            try self.service().add(self.applePay("€5.00", merchant: "SHOP"))
        }
        #expect(try store.changes().isEmpty)
    }

    @Test func secondIdenticalRequestIsAlreadyAdded() throws {
        let first = try #require(added(try service().add(applePay())))
        let second = try service().add(applePay())
        let stored = try #require(try LocalReader(store: store).transaction(id: first.0.id))
        #expect(second == .alreadyAdded(stored))
        #expect(try transactions().count == 1)
    }

    @Test func deletedTransactionDoesNotCountAsDuplicate() throws {
        let first = try #require(added(try service().add(applePay())))
        try TransactionRepository(store: store, writer: ChangeWriter(store: store)).delete(first.0.id)
        let second = try #require(added(try service().add(applePay())))
        #expect(second.0.id != first.0.id)
    }

    @Test func savedTransactionUsesInjectedNow() throws {
        let outcome = try #require(added(try service().add(applePay())))
        #expect(outcome.0.transactionDate == now)
        #expect(try LocalReader(store: store).transaction(id: outcome.0.id)?.transactionDate == now)
        #expect(outcome.0.id == outcome.0.id.lowercased())
    }

    @Test func descriptionLimitsUnicodeScalarsAtClusterBoundaries() {
        let original = ParsedAmount(amount: Decimal(string: "12.5")!, currency: "USD")
        let suffix = " · 12.50 USD"
        let accented = String(repeating: "e\u{0301}", count: 300)
        let withSuffix = ShortcutTransactionService.description(base: accented, original: original)
        #expect(withSuffix.unicodeScalars.count <= 255)
        #expect(withSuffix.hasSuffix(suffix))
        let head = String(withSuffix.unicodeScalars.dropLast(suffix.unicodeScalars.count))
        #expect(head.unicodeScalars.count % 2 == 0)
        #expect(head.unicodeScalars.last == "\u{0301}")
        #expect(head.unicodeScalars.count == 242)
        let plain = ShortcutTransactionService.description(base: accented, original: nil)
        #expect(plain.unicodeScalars.count == 254)
        #expect(plain.unicodeScalars.last == "\u{0301}")
        let family = "👨‍👩‍👧‍👦"
        let emoji = ShortcutTransactionService.description(
            base: String(repeating: family, count: 50), original: original)
        #expect(emoji.unicodeScalars.count <= 255)
        #expect(emoji.hasSuffix(suffix))
        let emojiHead = String(emoji.unicodeScalars.dropLast(suffix.unicodeScalars.count))
        #expect(emojiHead == String(repeating: family, count: 34))
    }

    @Test func applePayMerchantWhitespaceIsCollapsed() throws {
        let outcome = try #require(added(try service().add(applePay(merchant: "  HIGHLANDS\n\nCOFFEE   Q1 "))))
        #expect(outcome.0.description == "HIGHLANDS COFFEE Q1")
    }

    @Test func zeroRateCountsAsMissing() throws {
        try store.setRates(["USD": 1, "VND": 0, "EUR": 0])
        #expect(throws: ShortcutError.missingRate("VND")) {
            try self.service().add(self.applePay("$12.50", merchant: "APPLE.COM"))
        }
        try store.setRates(["USD": 1, "VND": 25000, "EUR": 0])
        #expect(throws: ShortcutError.missingRate("EUR")) {
            try self.service().add(self.applePay("€5.00", merchant: "SHOP"))
        }
        #expect(try store.changes().isEmpty)
    }

    @Test func convertedAmountRoundingToZeroFails() throws {
        try Fixtures.seed(store, [Fixtures.account("acc-usd", currency: "USD")])
        #expect(throws: ShortcutError.noAmount) {
            try self.service().add(
                ShortcutRequest(
                    source: .applePay(amountText: "1 ₫", merchant: "PHO"), accountId: "acc-usd", categoryId: nil))
        }
        #expect(try store.changes().isEmpty)
    }

    @Test func descriptionKeepsSuffixWhole() {
        let original = ParsedAmount(amount: Decimal(string: "12.5")!, currency: "USD")
        #expect(ShortcutTransactionService.description(base: "APPLE.COM", original: original) == "APPLE.COM · 12.50 USD")
        #expect(ShortcutTransactionService.description(base: "APPLE.COM", original: nil) == "APPLE.COM")
        let long = ShortcutTransactionService.description(base: String(repeating: "a", count: 400), original: original)
        #expect(long.count == 255)
        #expect(long.hasSuffix(" · 12.50 USD"))
    }

    @Test func errorMessagesAreLocalized() {
        #expect(ShortcutError.missingRate("EUR").message.contains("EUR"))
        #expect(ShortcutError.signedOut.message != "shortcuts.error.signedOut")
    }
}
