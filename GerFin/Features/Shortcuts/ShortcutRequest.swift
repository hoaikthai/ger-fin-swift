import Foundation

enum ShortcutSource: Equatable {
    case applePay(amountText: String, merchant: String?)
    case notification(text: String)
}

struct ShortcutRequest {
    let source: ShortcutSource
    let accountId: String
    let categoryId: String?
}
