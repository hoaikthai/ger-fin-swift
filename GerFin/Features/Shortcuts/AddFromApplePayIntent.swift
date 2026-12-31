import AppIntents
import Foundation

struct AddFromApplePayIntent: AppIntent {
    static let title: LocalizedStringResource = "shortcuts.applePay.title"
    static let openAppWhenRun = false

    @Parameter(title: "shortcuts.param.amount")
    var amount: String

    @Parameter(title: "shortcuts.param.merchant")
    var merchant: String?

    @Parameter(title: "shortcuts.param.account")
    var account: AccountEntity

    @Parameter(title: "shortcuts.param.category")
    var category: CategoryEntity?

    @Dependency var services: ShortcutServices

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let request = ShortcutRequest(
            source: .applePay(amountText: amount, merchant: merchant), accountId: account.id,
            categoryId: category?.id)
        return .result(dialog: IntentDialog(try services.add(request)))
    }
}
