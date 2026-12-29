import Foundation

enum Formatters {
    private static let minus = "\u{2212}"
    private static let locale = Locale(identifier: "en_US")

    static func currency(_ amount: Decimal, code: String) -> String {
        (amount < 0 ? minus : "") + unsignedCurrency(abs(amount), code: code)
    }

    /// `≈ ` marks a total that left out amounts it could not convert.
    static func currency(_ amount: Decimal, code: String, approximate: Bool) -> String {
        (approximate ? "≈ " : "") + currency(amount, code: code)
    }

    /// Formats `abs(amount)` with an explicit `+` or `−`, so the sign always comes from `positive`.
    static func signedCurrency(_ amount: Decimal, code: String, positive: Bool) -> String {
        (positive ? "+" : minus) + unsignedCurrency(abs(amount), code: code)
    }

    static func compactNumber(_ amount: Decimal) -> String {
        amount.formatted(.number.locale(locale).notation(.compactName).precision(.fractionLength(0...2)))
    }

    static func compactCurrency(_ amount: Decimal, code: String) -> String {
        let upper = code.uppercased()
        let number = compactNumber(abs(amount))
        let sign = amount < 0 ? minus : ""
        return sign + (upper == "VND" ? "₫" + number : "\(upper) \(number)")
    }

    static func date(_ date: Date, timeZone: TimeZone = .current) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let parts = calendar.dateComponents([.day, .month, .year], from: date)
        return String(format: "%02d/%02d/%04d", parts.day ?? 0, parts.month ?? 0, parts.year ?? 0)
    }

    private static func unsignedCurrency(_ amount: Decimal, code: String) -> String {
        let upper = code.uppercased()
        let isVND = upper == "VND"
        let number = amount.formatted(
            .number.locale(locale).grouping(.automatic).precision(.fractionLength(isVND ? 0 : 2))
        )
        return isVND ? "₫" + number : "\(upper) \(number)"
    }
}
