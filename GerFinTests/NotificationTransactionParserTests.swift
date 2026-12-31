import Foundation
import Testing

@testable import GerFin

struct NotificationTransactionParserTests {
    private let known: Set<String> = ["VND", "USD", "EUR", "JPY"]

    private func parse(_ text: String, default currency: String = "VND") -> Result<
        ParsedNotification, NotificationTransactionParser.Failure
    > {
        NotificationTransactionParser.parse(text, defaultCurrency: currency, knownCurrencies: known)
    }

    private func parsed(_ value: String, _ currency: String, _ type: TransactionType) -> Result<
        ParsedNotification, NotificationTransactionParser.Failure
    > {
        .success(ParsedNotification(amount: Decimal(string: value)!, currency: currency, type: type))
    }

    @Test func readsCreditAndIgnoresBalance() {
        let text = "TK 1903xxxx789 +5,000,000 VND luc 31/12/2026 10:15. SD: 12,345,678 VND. ND: LUONG T12"
        #expect(parse(text) == parsed("5000000", "VND", .income))
    }

    @Test func readsDebitAndIgnoresBalance() {
        let text = "TK 1903xxxx789 -120,000 VND luc 31/12/2026 12:01. SD: 7,345,678 VND. ND: GRAB FOOD"
        #expect(parse(text) == parsed("120000", "VND", .expense))
    }

    @Test func readsCardPaymentWithoutSign() {
        let text = "The TCB Credit *1234 thanh toan 250.000 VND tai HIGHLANDS COFFEE"
        #expect(parse(text) == parsed("250000", "VND", .expense))
    }

    @Test func readsEnglishCredit() {
        #expect(parse("Credit 1,500,000 VND to account 1903xxxx789") == parsed("1500000", "VND", .income))
    }

    @Test func readsEnglishDebit() {
        #expect(parse("Debit 75,000 VND") == parsed("75000", "VND", .expense))
    }

    @Test func readsForeignCurrency() {
        #expect(parse("Thanh toan 12.50 USD tai APPLE.COM") == parsed("12.50", "USD", .expense))
    }

    @Test func readsVietnameseWithDiacritics() {
        #expect(parse("Nhận 300.000đ từ NGUYEN VAN A") == parsed("300000", "VND", .income))
    }

    @Test func readsSymbolBeforeAmount() {
        #expect(parse("Payment $12.50 at STORE") == parsed("12.50", "USD", .expense))
    }

    @Test func signedAmountWithoutMarkerUsesDefaultCurrency() {
        #expect(parse("TK 1903xxxx789 +5,000,000 luc 31/12/2026") == parsed("5000000", "VND", .income))
    }

    @Test func signWinsOverWords() {
        #expect(parse("Ghi no TK 1903xxxx789 +200,000 VND") == parsed("200000", "VND", .income))
    }

    @Test func sameValueTwiceCountsOnce() {
        let text = "TK 1903xxxx789 -120,000 VND. Thanh toan 120,000 VND tai GRAB"
        #expect(parse(text) == parsed("120000", "VND", .expense))
    }

    @Test func ignoresVietnameseBalanceWords() {
        let text = "Thanh toan 50,000 VND. So du TK: 1,000,000 VND"
        #expect(parse(text) == parsed("50000", "VND", .expense))
    }

    @Test func ignoresEnglishBalance() {
        let text = "Purchase 20.00 USD at SHOP. Avail bal: 980.00 USD"
        #expect(parse(text) == parsed("20.00", "USD", .expense))
    }

    @Test func failsWithoutAmount() {
        #expect(parse("TK 1903xxxx789 luc 31/12/2026 10:15. ND: LUONG T12") == .failure(.noAmount))
    }

    @Test func failsWhenOnlyBalance() {
        #expect(parse("SD: 12,345,678 VND") == .failure(.noAmount))
    }

    @Test func failsOnInvalidDecimalForWholeCurrency() {
        #expect(parse("Thanh toan 12.5 VND") == .failure(.noAmount))
    }

    @Test func failsWithSeveralAmounts() {
        #expect(parse("Thanh toan 100,000 VND va 200,000 VND") == .failure(.severalAmounts))
    }

    @Test func failsWithSameValueInTwoCurrencies() {
        #expect(parse("Thanh toan 100 USD hoac 100 EUR") == .failure(.severalAmounts))
    }

    @Test func failsWithoutDirection() {
        #expect(parse("TK 1903xxxx789 100,000 VND luc 31/12/2026") == .failure(.noDirection))
    }

    @Test func failsWithConflictingWords() {
        #expect(parse("TK 1903xxxx789 ghi co ghi no 100,000 VND") == .failure(.conflictingDirection))
    }

    @Test func failsWithConflictingSigns() {
        #expect(parse("TK 1903xxxx789 +100,000 VND -100,000 VND") == .failure(.conflictingDirection))
    }

    @Test func shortWordsMatchWholeWordsOnly() {
        #expect(parse("chinh sach 100,000 VND") == .failure(.noDirection))
    }

    @Test func ignoresNumbersInsideWords() {
        #expect(parse("Debit 75,000 VND ND: T12 REF A1234") == parsed("75000", "VND", .expense))
    }

    @Test func dashBetweenDigitsIsNotASign() {
        #expect(parse("Debit 75,000 VND ngay 31-12-2026") == parsed("75000", "VND", .expense))
    }

    @Test func readsSpaceGroupedAmount() {
        #expect(parse("Debit 5 000 000 đ") == parsed("5000000", "VND", .expense))
    }

    @Test func doesNotJoinReferenceNumberToAmount() {
        #expect(parse("Thanh toan REF 123 50,000 VND") == parsed("50000", "VND", .expense))
    }

    @Test func creditCardNameIsNotADirection() {
        #expect(parse("Credit card *1234 payment 100 USD") == parsed("100", "USD", .expense))
    }
}
