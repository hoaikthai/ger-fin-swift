import Foundation

enum DebtError: Error, Equatable {
    case notFound
    case missingDebtCategory
    case exceedsBalance(Decimal)
    case nothingOwed
    case lockedField
    case currencyMismatch
}
