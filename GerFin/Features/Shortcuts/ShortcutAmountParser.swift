import Foundation

struct ParsedAmount: Equatable, Sendable {
    let amount: Decimal
    let currency: String
}

enum ShortcutAmountParser {
    private static let spaces: Set<Character> = [" ", "\u{00A0}", "\u{202F}"]

    static func parse(_ text: String, defaultCurrency: String, knownCurrencies: Set<String>) -> ParsedAmount? {
        let run = /\d(?:[\d.,\u{00A0}\u{202F} ]*\d)?/
        guard let match = text.firstMatch(of: run) else { return nil }
        if let previous = text[..<match.range.lowerBound].last, previous == "." || previous == "," { return nil }
        let rest =
            (String(text[..<match.range.lowerBound]) + " " + String(text[match.range.upperBound...]))
            .replacingOccurrences(of: "-", with: " ")
            .replacingOccurrences(of: "+", with: " ")
        guard !rest.contains(where: { $0.isASCII && $0.isNumber }) else { return nil }
        let tokens = rest.split(whereSeparator: \.isWhitespace).map(String.init)
        var currency = defaultCurrency.uppercased()
        if !tokens.isEmpty {
            let detected = Set(tokens.compactMap { CurrencyMarkers.code(for: $0, known: knownCurrencies) })
            guard detected.count == 1, let only = detected.first else { return nil }
            currency = only
        }
        guard let value = number(String(match.output), currency: currency) else { return nil }
        return ParsedAmount(amount: value, currency: currency)
    }

    static func number(_ digits: String, currency: String) -> Decimal? {
        guard !digits.isEmpty,
            digits.allSatisfy({ ($0.isASCII && $0.isNumber) || $0 == "." || $0 == "," || spaces.contains($0) })
        else { return nil }
        var integer = digits
        var fraction = ""
        if let index = digits.lastIndex(where: { $0 == "." || $0 == "," }) {
            let tail = String(digits[digits.index(after: index)...])
            if (1...2).contains(tail.count), tail.allSatisfy(\.isNumber) {
                integer = String(digits[..<index])
                guard !integer.contains(digits[index]) else { return nil }
                fraction = tail
            }
        }
        let groups = integer.split(
            omittingEmptySubsequences: false,
            whereSeparator: { $0 == "." || $0 == "," || spaces.contains($0) })
        guard let first = groups.first, !first.isEmpty, first.allSatisfy(\.isNumber) else { return nil }
        if groups.count > 1 {
            let separators = Set(integer.filter { !$0.isNumber }.map { spaces.contains($0) ? " " : $0 })
            guard separators.count == 1 else { return nil }
            guard first.count <= 3, groups.dropFirst().allSatisfy({ $0.count == 3 && $0.allSatisfy(\.isNumber) })
            else { return nil }
        }
        if AmountInput.isWholeOnly(currency: currency) {
            guard fraction.isEmpty || fraction == "00" else { return nil }
            fraction = ""
        }
        let whole = groups.joined()
        let literal = fraction.isEmpty ? whole : whole + "." + fraction
        guard let value = Decimal(string: literal, locale: Locale(identifier: "en_US_POSIX")),
            value != 0, value <= .maxMoneyMagnitude
        else { return nil }
        return value
    }
}
