import Foundation

enum TransactionType: String, Decodable, Sendable {
    case income
    case expense
}

struct Transaction: Decodable, Equatable, Sendable, Identifiable {
    struct Category: Decodable, Equatable, Sendable {
        let name: String
    }

    struct Account: Decodable, Equatable, Sendable {
        let currency: String
    }

    let id: String
    let type: TransactionType
    let amount: Double
    let description: String
    let transactionDate: Date
    let category: Category?
    let account: Account?
    let baseCurrency: String

    /// `amount` is in the account's currency.
    var currency: String { account?.currency ?? baseCurrency }
    var isIncome: Bool { type == .income }
}
