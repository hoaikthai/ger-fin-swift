import Foundation

enum CurrencyMarkers {
    static func code(for marker: String, known: Set<String>) -> String? {
        let trimmed = marker.trimmingCharacters(in: .whitespacesAndNewlines)
        switch trimmed {
        case "₫", "đ", "Đ": return "VND"
        case "$": return "USD"
        case "€": return "EUR"
        default: break
        }
        if trimmed.lowercased() == "vnđ" { return "VND" }
        guard trimmed.count == 3, trimmed.allSatisfy({ $0.isASCII && $0.isLetter }) else { return nil }
        let upper = trimmed.uppercased()
        if upper == "VND" || upper == "USD" || upper == "EUR" { return upper }
        return known.contains(upper) ? upper : nil
    }
}
