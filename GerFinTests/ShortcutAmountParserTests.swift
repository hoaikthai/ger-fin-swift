import Foundation
import Testing

@testable import GerFin

struct ShortcutAmountParserTests {
    private let known: Set<String> = ["VND", "USD", "EUR", "JPY"]

    private func parse(_ text: String, default currency: String = "VND") -> ParsedAmount? {
        ShortcutAmountParser.parse(text, defaultCurrency: currency, knownCurrencies: known)
    }

    private func amount(_ value: String, _ currency: String) -> ParsedAmount {
        ParsedAmount(amount: Decimal(string: value)!, currency: currency)
    }

    @Test(
        arguments: [
            ("₫120.000", "120000", "VND"),
            ("120,000 VND", "120000", "VND"),
            ("120,000.00 VND", "120000", "VND"),
            ("120.000,00 ₫", "120000", "VND"),
            ("5 000 000 đ", "5000000", "VND"),
            ("$12.50", "12.50", "USD"),
            ("-12.50 USD", "12.50", "USD"),
            ("€1.234,56", "1234.56", "EUR"),
            ("1,234.5 USD", "1234.5", "USD"),
            ("1,234 USD", "1234", "USD"),
            ("120000", "120000", "VND"),
            ("-120,000 vnd", "120000", "VND"),
            ("1,500 JPY", "1500", "JPY"),
        ])
    func parsesAmounts(text: String, value: String, currency: String) {
        #expect(parse(text) == amount(value, currency))
    }

    @Test func usesDefaultCurrencyWithoutMarker() {
        #expect(parse("12.50", default: "USD") == amount("12.50", "USD"))
    }

    @Test(arguments: ["120,50 VND", "0 VND", "", "abc", "99999999999999 VND", "10000000000000 USD", "5 XYZ"])
    func rejectsInvalid(text: String) {
        #expect(parse(text) == nil)
    }

    @Test func numberAppliesSeparatorRules() {
        #expect(ShortcutAmountParser.number("120.000", currency: "VND") == 120000)
        #expect(ShortcutAmountParser.number("120.00", currency: "VND") == 120)
        #expect(ShortcutAmountParser.number("12,5", currency: "VND") == nil)
        #expect(ShortcutAmountParser.number("12,5", currency: "USD") == Decimal(string: "12.5"))
        #expect(ShortcutAmountParser.number("", currency: "USD") == nil)
    }

    @Test func markersMapToCodes() {
        #expect(CurrencyMarkers.code(for: "₫", known: []) == "VND")
        #expect(CurrencyMarkers.code(for: "đ", known: []) == "VND")
        #expect(CurrencyMarkers.code(for: "vnd", known: []) == "VND")
        #expect(CurrencyMarkers.code(for: "$", known: []) == "USD")
        #expect(CurrencyMarkers.code(for: "€", known: []) == "EUR")
        #expect(CurrencyMarkers.code(for: "eur", known: []) == "EUR")
        #expect(CurrencyMarkers.code(for: "jpy", known: ["JPY"]) == "JPY")
        #expect(CurrencyMarkers.code(for: "JPY", known: []) == nil)
        #expect(CurrencyMarkers.code(for: "abc", known: ["JPY"]) == nil)
    }
}
