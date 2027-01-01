import Foundation

@MainActor
final class ShortcutServices {
    let reader: LocalReader
    let service: ShortcutTransactionService
    let log: ShortcutRunLog
    private let now: () -> Date

    init(
        reader: LocalReader, service: ShortcutTransactionService, log: ShortcutRunLog,
        now: @escaping () -> Date = Date.init
    ) {
        self.reader = reader
        self.service = service
        self.log = log
        self.now = now
    }

    convenience init(environment: AppEnvironment) {
        self.init(
            reader: environment.reader,
            service: ShortcutTransactionService(
                reader: environment.reader, transactions: environment.transactions, recent: RecentShortcutSaves(),
                isSignedIn: { [session = environment.session] in session.isAuthenticated }),
            log: environment.shortcutLog)
    }

    func add(_ request: ShortcutRequest) throws -> LocalizedStringResource {
        var account: AccountDTO?
        do {
            account = try reader.all(AccountDTO.self).first { $0.id == request.accountId }
            let currency = account?.currency ?? ""
            let outcome = try service.add(request)
            record(request, account: account, result: result(for: outcome, currency: currency))
            return ShortcutDialog.text(for: outcome, currency: currency)
        } catch {
            record(request, account: account, result: .failed(message: Self.failureMessage(for: error)))
            throw error
        }
    }

    static func failureMessage(for error: any Error) -> String {
        (error as? ShortcutError)?.message ?? String(localized: "errors.unexpected")
    }

    private func record(_ request: ShortcutRequest, account: AccountDTO?, result: ShortcutRunEntry.Result) {
        log.append(
            ShortcutRunEntry(
                id: UUID(), date: now(), action: Self.action(for: request.source), input: Self.input(for: request.source),
                accountName: account?.name ?? "", result: result))
    }

    private static func action(for source: ShortcutSource) -> ShortcutRunEntry.Action {
        switch source {
        case .applePay: .applePay
        case .notification: .notification
        }
    }

    private static func input(for source: ShortcutSource) -> String {
        switch source {
        case .applePay(let amountText, let merchant):
            let name = merchant?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            return name.isEmpty ? amountText : "\(amountText) · \(name)"
        case .notification(let text):
            return text
        }
    }

    private func result(for outcome: ShortcutOutcome, currency: String) -> ShortcutRunEntry.Result {
        switch outcome {
        case .added(let row, let categoryName, let original):
            .added(
                amount: row.amount, currency: currency, category: categoryName,
                categoryIcon: categoryIcon(row.categoryId),
                converted: original.map { Formatters.currency($0.amount, code: $0.currency) })
        case .alreadyAdded(let row):
            .alreadyAdded(amount: row.amount, currency: currency)
        }
    }

    private func categoryIcon(_ id: String?) -> String? {
        guard let id, let categories = try? reader.all(CategoryDTO.self) else { return nil }
        return categories.first { $0.id == id }.map(EmojiIcon.category)
    }
}
