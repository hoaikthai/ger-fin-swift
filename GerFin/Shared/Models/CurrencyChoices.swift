import Foundation

enum CurrencyChoices {
    @MainActor static func codes(rates: [String: Double], baseCurrency: String, extra: [String] = []) -> [String] {
        Set(rates.keys).union([DashboardViewModel.fallbackCurrency, baseCurrency]).union(extra).sorted()
    }
}
