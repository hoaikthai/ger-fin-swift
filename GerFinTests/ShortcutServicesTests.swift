import Foundation
import Testing

@testable import GerFin

@MainActor
struct ShortcutServicesTests {
    private let request = ShortcutRequest(
        source: .applePay(amountText: "120.000 ₫", merchant: nil), accountId: "no-such-account", categoryId: nil)

    private func environment() -> AppEnvironment {
        AppEnvironment.make(
            arguments: [AppEnvironment.stubLaunchArgument, AppEnvironment.signedInLaunchArgument], info: [:])
    }

    @Test func storedTokenCountsAsSignedIn() {
        let environment = environment()
        environment.session.needsSignIn = true
        let services = ShortcutServices(environment: environment)

        #expect(throws: ShortcutError.accountUnavailable) { try services.service.add(request) }
    }

    @Test func loggedOutSessionIsSignedOut() {
        let environment = environment()
        let services = ShortcutServices(environment: environment)
        environment.session.logout()

        #expect(throws: ShortcutError.signedOut) { try services.service.add(request) }
    }
}

@MainActor
final class ShortcutServicesLogTests {
    private let suiteName = "ShortcutServicesLogTests.\(UUID().uuidString)"
    private let defaults: UserDefaults
    private let store: LocalStore
    private let logURL: URL
    private let log: ShortcutRunLog
    private let services: ShortcutServices

    init() throws {
        defaults = UserDefaults(suiteName: suiteName)!
        store = try Fixtures.store()
        try Fixtures.seed(
            store,
            [
                Fixtures.account("acc-1", currency: "VND"),
                Fixtures.category("food", name: "Food", type: "expense"),
                Fixtures.category("salary", name: "Salary", type: "income"),
                Fixtures.settings(hiddenCategoryIds: []),
            ])
        try store.setRates(["USD": 1, "VND": 25000])
        logURL = FileManager.default.temporaryDirectory.appending(path: "shortcut-log-\(UUID().uuidString).json")
        log = ShortcutRunLog(fileURL: logURL)
        let reader = LocalReader(store: store)
        services = ShortcutServices(
            reader: reader,
            service: ShortcutTransactionService(
                reader: reader,
                transactions: TransactionRepository(store: store, writer: ChangeWriter(store: store)),
                recent: RecentShortcutSaves(defaults: defaults), isSignedIn: { true }),
            log: log)
    }

    deinit {
        UserDefaults().removePersistentDomain(forName: suiteName)
        try? FileManager.default.removeItem(at: logURL)
    }

    private func notification(_ text: String, account: String = "acc-1") -> ShortcutRequest {
        ShortcutRequest(source: .notification(text: text), accountId: account, categoryId: "food")
    }

    @Test func addedNotificationIsLogged() throws {
        let text = "Debit -120,000 VND\nHIGHLANDS"

        _ = try services.add(notification(text))

        let entry = try #require(log.entries.first)
        #expect(log.entries.count == 1)
        #expect(entry.action == .notification)
        #expect(entry.input == text)
        #expect(entry.accountName == "Account acc-1")
        #expect(entry.result == .added(amount: -120_000, currency: "VND", category: "Food", converted: nil))
    }

    @Test func convertedApplePayIsLogged() throws {
        _ = try services.add(
            ShortcutRequest(
                source: .applePay(amountText: "$12.50", merchant: " APPLE.COM "), accountId: "acc-1", categoryId: "food"))

        let entry = try #require(log.entries.first)
        #expect(entry.action == .applePay)
        #expect(entry.input == "$12.50 · APPLE.COM")
        #expect(
            entry.result
                == .added(
                    amount: -312_500, currency: "VND", category: "Food",
                    converted: Formatters.currency(Decimal(string: "12.50")!, code: "USD")))
    }

    @Test func applePayWithoutMerchantLogsTheAmountOnly() throws {
        for merchant in [nil, "  "] {
            _ = try? services.add(
                ShortcutRequest(
                    source: .applePay(amountText: "45.000 ₫", merchant: merchant), accountId: "acc-1",
                    categoryId: "food"))
        }

        #expect(log.entries.map(\.input) == ["45.000 ₫", "45.000 ₫"])
    }

    @Test func alreadyAddedIsLogged() throws {
        let text = "Debit -120,000 VND"
        _ = try services.add(notification(text))

        _ = try services.add(notification(text))

        #expect(log.entries.count == 2)
        #expect(log.entries.first?.result == .alreadyAdded(amount: -120_000, currency: "VND"))
        #expect(log.entries.first?.input == text)
    }

    @Test func failureIsLoggedAndTheSameErrorIsThrown() throws {
        #expect(throws: ShortcutError.noAmount) { try services.add(notification("Debit at HIGHLANDS")) }

        let entry = try #require(log.entries.first)
        #expect(log.entries.count == 1)
        #expect(entry.input == "Debit at HIGHLANDS")
        #expect(entry.accountName == "Account acc-1")
        #expect(entry.result == .failed(message: ShortcutError.noAmount.message))
    }

    @Test func unknownAccountIsLoggedWithoutAName() throws {
        #expect(throws: ShortcutError.accountUnavailable) {
            try services.add(notification("Debit -120,000 VND", account: "missing"))
        }

        #expect(log.entries.first?.accountName == "")
        #expect(log.entries.first?.result == .failed(message: ShortcutError.accountUnavailable.message))
    }

    @Test func otherErrorsUseTheUnexpectedMessage() {
        struct Broken: Error {}

        #expect(ShortcutServices.failureMessage(for: Broken()) == String(localized: "errors.unexpected"))
        #expect(ShortcutServices.failureMessage(for: ShortcutError.noCategory) == ShortcutError.noCategory.message)
    }

    @Test func environmentServicesWriteToTheSharedLog() throws {
        let environment = AppEnvironment.make(
            arguments: [AppEnvironment.stubLaunchArgument, AppEnvironment.signedInLaunchArgument], info: [:])
        let services = ShortcutServices(environment: environment)
        let request = ShortcutRequest(
            source: .applePay(amountText: "120.000 ₫", merchant: nil), accountId: "no-such-account", categoryId: nil)

        #expect(throws: ShortcutError.accountUnavailable) { try services.add(request) }

        #expect(environment.shortcutLog.entries.count == 1)
        #expect(environment.shortcutLog.entries.first?.input == "120.000 ₫")
    }
}
