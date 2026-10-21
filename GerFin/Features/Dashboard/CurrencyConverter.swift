import Foundation

/// USD-based conversion, the same formula as the API (`amount / rate[from] × rate[to]`).
struct CurrencyConverter: Sendable {
    let rates: [String: Double]

    func convert(_ amount: Double, from: String, to: String) -> Double? {
        if from == to { return amount }
        var usd = amount
        if from != "USD" {
            guard let rate = rates[from], rate != 0 else { return nil }
            usd = amount / rate
        }
        if to == "USD" { return usd }
        guard let rate = rates[to] else { return nil }
        return usd * rate
    }
}
