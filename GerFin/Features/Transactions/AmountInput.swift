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

    static func parse(_ text: String, wholeOnly: Bool) -> Double? {
        let cleaned = sanitize(text, wholeOnly: wholeOnly).replacingOccurrences(of: ",", with: ".")
        guard cleaned.contains(where: \.isNumber), let value = Double(cleaned), value.isFinite, value != 0 else { return nil }
        return value
    }

    static func format(_ magnitude: Double, wholeOnly: Bool) -> String {
        if wholeOnly { return String(format: "%.0f", magnitude) }
        var text = String(format: "%.2f", magnitude)
        while text.hasSuffix("0") { text.removeLast() }
        if text.hasSuffix(".") { text.removeLast() }
        return text
    }
}
