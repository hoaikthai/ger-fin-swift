import Foundation

enum ShortcutError: Error, Equatable {
    case signedOut
    case accountUnavailable
    case noAmount
    case severalAmounts
    case noDirection
    case conflictingDirection
    case missingRate(String)
    case categoryTypeMismatch
    case noCategory

    init(_ failure: NotificationTransactionParser.Failure) {
        switch failure {
        case .noAmount: self = .noAmount
        case .severalAmounts: self = .severalAmounts
        case .noDirection: self = .noDirection
        case .conflictingDirection: self = .conflictingDirection
        }
    }

    var message: String {
        switch self {
        case .signedOut: String(localized: "shortcuts.error.signedOut")
        case .accountUnavailable: String(localized: "shortcuts.error.accountUnavailable")
        case .noAmount: String(localized: "shortcuts.error.noAmount")
        case .severalAmounts: String(localized: "shortcuts.error.severalAmounts")
        case .noDirection: String(localized: "shortcuts.error.noDirection")
        case .conflictingDirection: String(localized: "shortcuts.error.conflictingDirection")
        case .missingRate(let currency): String(localized: "shortcuts.error.missingRate \(currency)")
        case .categoryTypeMismatch: String(localized: "shortcuts.error.categoryTypeMismatch")
        case .noCategory: String(localized: "shortcuts.error.noCategory")
        }
    }
}

extension ShortcutError: LocalizedError {
    var errorDescription: String? { message }
}
