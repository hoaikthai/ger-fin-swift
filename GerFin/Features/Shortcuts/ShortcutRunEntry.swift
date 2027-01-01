import Foundation

struct ShortcutRunEntry: Codable, Identifiable, Equatable {
    enum Action: String, Codable {
        case applePay
        case notification
    }

    enum Result: Codable, Equatable {
        case added(amount: Decimal, currency: String, category: String, categoryIcon: String?, converted: String?)
        case alreadyAdded(amount: Decimal, currency: String)
        case failed(message: String)
    }

    let id: UUID
    let date: Date
    let action: Action
    let input: String
    let accountName: String
    let result: Result
}
