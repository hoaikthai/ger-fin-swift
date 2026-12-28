import Foundation

enum ImportCode<Known: RawRepresentable & Hashable & Sendable>: Codable, Hashable, Sendable where Known.RawValue == String {
    case known(Known)
    case unknown(String)

    init(rawValue: String) {
        self = Known(rawValue: rawValue).map(Self.known) ?? .unknown(rawValue)
    }

    var rawValue: String {
        switch self {
        case .known(let code): code.rawValue
        case .unknown(let raw): raw
        }
    }

    init(from decoder: any Decoder) throws {
        self.init(rawValue: try decoder.singleValueContainer().decode(String.self))
    }

    func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawValue)
    }
}

enum InvalidRowReason: String, Hashable, Sendable {
    case badDate, badAmount, zeroAmount, amountTooLarge, badCurrency, walletCurrency, missingId, duplicateId, missingWallet,
        missingCategory
}

enum UnpairedLegReason: String, Hashable, Sendable {
    case noMatch, ambiguous, walletSkipped, sameAccount
}

enum ImportWarningCode: String, Hashable, Sendable {
    case noRate, noteTruncated, amountRounded, walletCurrencyMismatch
}
