import AppIntents
import Foundation

struct AddFromNotificationIntent: AppIntent {
    static let title: LocalizedStringResource = "shortcuts.notification.title"
    static let openAppWhenRun = false

    @Parameter(title: "shortcuts.param.notification", description: "shortcuts.param.notification.description")
    var notification: String

    @Parameter(title: "shortcuts.param.account")
    var account: AccountEntity

    @Parameter(title: "shortcuts.param.category")
    var category: CategoryEntity?

    @Dependency var services: ShortcutServices

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let request = ShortcutRequest(
            source: .notification(text: notification), accountId: account.id, categoryId: category?.id)
        return .result(dialog: IntentDialog(try services.add(request)))
    }
}
