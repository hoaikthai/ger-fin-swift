import Foundation

enum ImportText {
    static func reason(_ code: ImportCode<InvalidRowReason>) -> String {
        guard case .known(let reason) = code else { return String(localized: "import.reason.unknown") }
        switch reason {
        case .badDate: return String(localized: "import.reason.badDate")
        case .badAmount: return String(localized: "import.reason.badAmount")
        case .zeroAmount: return String(localized: "import.reason.zeroAmount")
        case .amountTooLarge: return String(localized: "import.reason.amountTooLarge")
        case .badCurrency: return String(localized: "import.reason.badCurrency")
        case .walletCurrency: return String(localized: "import.reason.walletCurrency")
        case .missingId: return String(localized: "import.reason.missingId")
        case .duplicateId: return String(localized: "import.reason.duplicateId")
        case .missingWallet: return String(localized: "import.reason.missingWallet")
        case .missingCategory: return String(localized: "import.reason.missingCategory")
        }
    }

    static func reason(_ code: ImportCode<UnpairedLegReason>) -> String {
        guard case .known(let reason) = code else { return String(localized: "import.reason.unknown") }
        switch reason {
        case .noMatch: return String(localized: "import.reason.noMatch")
        case .ambiguous: return String(localized: "import.reason.ambiguous")
        case .walletSkipped: return String(localized: "import.reason.walletSkipped")
        case .sameAccount: return String(localized: "import.reason.sameAccount")
        }
    }

    static func warning(_ code: ImportCode<ImportWarningCode>, currency: String? = nil) -> String {
        guard case .known(let warning) = code else { return String(localized: "import.warning.unknown") }
        switch warning {
        case .noRate: return String(localized: "import.warning.noRate \(currency ?? "")")
        case .noteTruncated: return String(localized: "import.warning.noteTruncated")
        case .amountRounded: return String(localized: "import.warning.amountRounded")
        case .walletCurrencyMismatch: return String(localized: "import.warning.walletCurrencyMismatch")
        }
    }

    static func day(_ text: String) -> String {
        guard let date = try? Date(text, strategy: .iso8601.year().month().day()) else { return text }
        return date.formatted(Date.FormatStyle(date: .abbreviated, time: .omitted, timeZone: .gmt))
    }

    static func month(_ key: String) -> String {
        guard let date = try? Date(key + "-01", strategy: .iso8601.year().month().day()) else { return key }
        return date.formatted(Date.FormatStyle(timeZone: .gmt).month(.wide).year())
    }
}
