import Foundation

enum AmountInput {
    static let maxIntegerDigits = Decimal.maxMoneyMagnitude.description.prefix { $0 != "." }.count

    static func display(_ raw: String) -> String {
        let parts = raw.split(separator: ".", maxSplits: 1, omittingEmptySubsequences: false)
        let integer = String(parts.first ?? "")
        var grouped = ""
        for (index, character) in integer.enumerated() {
            if index > 0, (integer.count - index) % 3 == 0 { grouped.append(",") }
            grouped.append(character)
        }
        guard parts.count > 1 else { return grouped }
        return grouped + "." + parts[1]
    }

    static func applying(_ key: NumberPadKey, to raw: String, wholeOnly: Bool) -> String {
        let hasSeparator = raw.contains(".")
        let integerDigits = raw.prefix { $0 != "." }.count
        switch key {
        case .digit(let digit):
            if hasSeparator {
                let decimals = raw.count - integerDigits - 1
                return decimals < 2 ? raw + String(digit) : raw
            }
            if raw == "0" { return String(digit) }
            return integerDigits < maxIntegerDigits ? raw + String(digit) : raw
        case .thousand:
            guard !hasSeparator, raw.contains(where: { $0.isNumber && $0 != "0" }),
                integerDigits + 3 <= maxIntegerDigits
            else { return raw }
            return raw + "000"
        case .decimal:
            guard !wholeOnly, !hasSeparator else { return raw }
            return raw.isEmpty ? "0." : raw + "."
        case .delete:
            return String(raw.dropLast())
        }
    }

    static func raw(fromEditing typed: String, wholeOnly: Bool) -> String {
        let commas = typed.filter { $0 == "," }.count
        let ungrouped =
            wholeOnly || commas > 1 || typed.contains(".") ? typed.replacingOccurrences(of: ",", with: "") : typed
        return sanitize(ungrouped, wholeOnly: wholeOnly).replacingOccurrences(of: ",", with: ".")
    }

    static func symbol(currency: String) -> String {
        let code = currency.uppercased()
        return code == "VND" ? "\u{20AB}" : code
    }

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
