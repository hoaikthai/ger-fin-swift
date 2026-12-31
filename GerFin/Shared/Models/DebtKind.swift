import Foundation

enum DebtKind: String, Codable, Sendable {
    case lent
    case borrowed
    case collected
    case repaid

    var sign: Int {
        switch self {
        case .lent, .repaid: 1
        case .borrowed, .collected: -1
        }
    }

    var transactionType: TransactionType {
        switch self {
        case .lent, .repaid: .expense
        case .borrowed, .collected: .income
        }
    }
}
