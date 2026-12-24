import Foundation

enum AmountInput {
    static func isWholeOnly(currency: String) -> Bool {
        currency.uppercased() == "VND"
    }

    static func sanitize(_ text: String, wholeOnly: Bool) -> String {
        var result = ""
        var separatorSeen = false
        var decimals = 0
        for character in text {
            if character.isASCII, character.isNumber {
                if separatorSeen {
                    guard decimals < 2 else { continue }
                    decimals += 1
                }
                result.append(character)
            } else if character == "." || character == ",", !separatorSeen {
                if wholeOnly { return result }
                separatorSeen = true
                result.append(character)
            }
        }
        return result
    }

    static func parse(_ text: String, wholeOnly: Bool, locale: Locale = .current) -> Decimal? {
        guard let value = value(of: text, wholeOnly: wholeOnly, locale: locale), value != 0,
            abs(value) <= .maxMoneyMagnitude
        else { return nil }
        return value
    }

    static func error(for text: String, wholeOnly: Bool, locale: Locale = .current) -> String? {
        let cleaned = sanitize(text, wholeOnly: wholeOnly)
        guard cleaned.contains(where: \.isNumber) else { return nil }
        if let value = value(of: text, wholeOnly: wholeOnly, locale: locale), abs(value) <= .maxMoneyMagnitude {
            return nil
        }
        return String(localized: "validation.amount.tooLarge")
    }

    static func format(_ magnitude: Decimal, wholeOnly: Bool) -> String {
        var value = magnitude
        var rounded = Decimal()
        NSDecimalRound(&rounded, &value, wholeOnly ? 0 : 2, .plain)
        return rounded.description
    }

    private static func value(of text: String, wholeOnly: Bool, locale: Locale) -> Decimal? {
        let separator = locale.decimalSeparator ?? "."
        let cleaned = sanitize(text, wholeOnly: wholeOnly)
            .replacingOccurrences(of: ",", with: ".")
            .replacingOccurrences(of: ".", with: separator)
        guard cleaned.contains(where: \.isNumber) else { return nil }
        return Decimal(string: cleaned, locale: locale)
    }
}
