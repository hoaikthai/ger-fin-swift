import Foundation
import Testing

@testable import GerFin

struct FormattersTests {
    @Test func formatsVND() {
        #expect(Formatters.currency(25_430_000, code: "VND") == "₫25,430,000")
        #expect(Formatters.currency(0, code: "VND") == "₫0")
        #expect(Formatters.currency(1_234.6, code: "vnd") == "₫1,235")
    }

    @Test func formatsOtherCurrenciesWithCodeAndDecimals() {
        #expect(Formatters.currency(1_200.5, code: "USD") == "USD 1,200.50")
    }

    @Test func negativeAmountsUseMinusSign() {
        #expect(Formatters.currency(-500_000, code: "VND") == "\u{2212}₫500,000")
    }

    @Test func signedCurrencyUsesAbsoluteValue() {
        #expect(Formatters.signedCurrency(450_000, code: "VND", positive: false) == "\u{2212}₫450,000")
        #expect(Formatters.signedCurrency(-450_000, code: "VND", positive: false) == "\u{2212}₫450,000")
        #expect(Formatters.signedCurrency(-8_500_000, code: "VND", positive: true) == "+₫8,500,000")
    }

    @Test func formatsCompactAmounts() {
        #expect(Formatters.compactNumber(0) == "0")
        #expect(Formatters.compactNumber(5_000_000) == "5M")
        #expect(Formatters.compactNumber(17_050_000) == "17.05M")
        #expect(Formatters.compactNumber(250_000) == "250K")
        #expect(Formatters.compactCurrency(17_050_000, code: "VND") == "₫17.05M")
        #expect(Formatters.compactCurrency(1_500, code: "usd") == "USD 1.5K")
    }

    @Test func formatsDateInGivenTimeZone() throws {
        let date = Date(timeIntervalSince1970: 1_705_276_800)  // 2024-01-15T00:00:00Z
        #expect(Formatters.date(date, timeZone: try #require(TimeZone(identifier: "UTC"))) == "15/01/2024")
        #expect(Formatters.date(date, timeZone: try #require(TimeZone(identifier: "Asia/Ho_Chi_Minh"))) == "15/01/2024")
        #expect(Formatters.date(date, timeZone: try #require(TimeZone(identifier: "America/New_York"))) == "14/01/2024")
    }
}
