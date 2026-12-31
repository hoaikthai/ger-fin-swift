import Foundation

struct ParsedAmount: Equatable, Sendable {
    let amount: Decimal
    let currency: String
}

enum ShortcutAmountParser {
    static func parse(_ text: String, defaultCurrency: String, knownCurrencies: Set<String>) -> ParsedAmount? {
        let run = /\d(?:[\d.,\u{00A0}\u{202F} ]*\d)?/
        guard let match = text.firstMatch(of: run) else { return nil }
        let rest =
            (String(text[..<match.range.lowerBound]) + " " + String(text[match.range.upperBound...]))
            .replacingOccurrences(of: "-", with: " ")
            .replacingOccurrences(of: "+", with: " ")
        let tokens = rest.split(whereSeparator: \.isWhitespace).map(String.init)
        var currency = defaultCurrency.uppercased()
        if !tokens.isEmpty {
            guard let detected = tokens.lazy.compactMap({ CurrencyMarkers.code(for: $0, known: knownCurrencies) }).first
            else { return nil }
            currency = detected
        }
        guard let value = number(String(match.output), currency: currency) else { return nil }
        return ParsedAmount(amount: value, currency: currency)
    }

    static func number(_ digits: String, currency: String) -> Decimal? {
        let cleaned = digits.filter { $0.isASCII && ($0.isNumber || $0 == "." || $0 == ",") }
        guard cleaned.contains(where: \.isNumber) else { return nil }
        let separators = CharacterSet(charactersIn: ".,")
        var integer = cleaned
        var fraction = ""
        if let index = cleaned.lastIndex(where: { $0 == "." || $0 == "," }) {
            let tail = String(cleaned[cleaned.index(after: index)...])
            if (1...2).contains(tail.count) {
                integer = String(cleaned[..<index])
                fraction = tail
            }
        }
        if AmountInput.isWholeOnly(currency: currency) {
            guard fraction.isEmpty || fraction.allSatisfy({ $0 == "0" }) else { return nil }
            fraction = ""
        }
        integer = integer.components(separatedBy: separators).joined()
        guard !integer.isEmpty else { return nil }
        let literal = fraction.isEmpty ? integer : integer + "." + fraction
        guard let value = Decimal(string: literal, locale: Locale(identifier: "en_US_POSIX")),
            value != 0, value <= .maxMoneyMagnitude
        else { return nil }
        return value
    }
}
