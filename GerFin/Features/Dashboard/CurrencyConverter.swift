import Foundation

/// USD-based conversion, the same formula as the API (`amount / rate[from] × rate[to]`).
struct CurrencyConverter: Sendable {
    let rates: [String: Double]

    func convert(_ amount: Decimal, from: String, to: String) -> Decimal? {
        if from == to { return amount }
        var usd = amount
        if from != "USD" {
            guard let rate = rate(of: from), rate != 0 else { return nil }
            usd = amount / rate
        }
        if to == "USD" { return usd }
        guard let rate = rate(of: to) else { return nil }
        return usd * rate
    }

    private func rate(of currency: String) -> Decimal? {
        rates[currency].flatMap { Decimal(rate: $0) }
    }
}
