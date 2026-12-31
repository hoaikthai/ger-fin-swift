import Foundation

@MainActor
final class ShortcutServices {
    let reader: LocalReader
    let service: ShortcutTransactionService

    init(environment: AppEnvironment) {
        reader = environment.reader
        service = ShortcutTransactionService(
            reader: environment.reader, transactions: environment.transactions, recent: RecentShortcutSaves(),
            isSignedIn: { [session = environment.session] in session.isAuthenticated })
    }

    func add(_ request: ShortcutRequest) throws -> LocalizedStringResource {
        let currency = try reader.all(AccountDTO.self).first { $0.id == request.accountId }?.currency ?? ""
        let outcome = try service.add(request)
        return ShortcutDialog.text(for: outcome, currency: currency)
    }
}
