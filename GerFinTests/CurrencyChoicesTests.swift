import Testing

@testable import GerFin

@MainActor
struct CurrencyChoicesTests {
    @Test func unionSortedWithFallback() {
        let codes = CurrencyChoices.codes(rates: ["EUR": 1, "VND": 1], baseCurrency: "JPY", extra: ["GBP"])

        #expect(codes == ["EUR", "GBP", "JPY", "USD", "VND"])
    }
}
