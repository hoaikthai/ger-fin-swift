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
        #expect(parse("Nhận tiền 300.000đ từ NGUYEN VAN A") == parsed("300000", "VND", .income))
    }

    @Test func readsSymbolBeforeAmount() {
        #expect(parse("Payment $12.50 at STORE") == parsed("12.50", "USD", .expense))
    }

    @Test func signedAmountWithoutMarkerUsesDefaultCurrency() {
        #expect(parse("TK 1903xxxx789 +5,000,000. Luc 31/12/2026") == parsed("5000000", "VND", .income))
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

    @Test func balanceFarAfterLimitMarkerIsIgnored() {
        let text = "Thanh toan 250,000 tai CIRCLE K. Han muc con lai: 49,750,000 VND"
        #expect(parse(text) == .failure(.noAmount))
    }

    @Test func balanceFarAfterBalanceMarkerIsIgnored() {
        let text = "Thanh toan 120,000 tai X. So du kha dung cua quy khach: 5,000,000 VND"
        #expect(parse(text) == .failure(.noAmount))
    }

    @Test func amountBeforeAvailableLimitIsRead() {
        let text = "Payment 50.00 EUR. Available limit: 1,000.00 EUR"
        #expect(parse(text) == parsed("50.00", "EUR", .expense))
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

    @Test func failsOnSpaceGroupedAmount() {
        #expect(parse("Debit 5 000 000 đ") == .failure(.noAmount))
    }

    @Test func failsAfterTime() {
        #expect(parse("Thanh toan luc 10:15 500 VND") == .failure(.noAmount))
    }

    @Test func doesNotJoinCodeToSpaceGroupedAmount() {
        #expect(parse("Thanh toan Ma GD 123 500 000 VND") == .failure(.noAmount))
    }

    @Test func doesNotJoinDateToSpaceGroupedAmount() {
        #expect(parse("Thanh toan ngay 31/12 100 000 VND") == .failure(.noAmount))
    }

    @Test func failsOnSignedAmountWithUnknownCurrency() {
        #expect(parse("-50 GBP") == .failure(.noAmount))
    }

    @Test func recipientWordIsNotIncome() {
        let text = "Quy khach da chuyen 500,000 VND cho nguoi nhan NGUYEN VAN A"
        #expect(parse(text) == .failure(.noDirection))
    }

    @Test func refundOfPaymentConflicts() {
        #expect(parse("Hoan tien thanh toan 50,000 VND") == .failure(.conflictingDirection))
    }

    @Test func readsRefundAsIncome() {
        #expect(parse("Refund 50,000 VND tu SHOPEE") == parsed("50000", "VND", .income))
    }

    @Test func ignoresDirectionWordsInMemo() {
        #expect(parse("TK 1903xxxx789 100,000 VND. ND: thanh toan tien nha") == .failure(.noDirection))
    }

    @Test func ignoresDirectionWordsAfterNoiDung() {
        #expect(parse("TK 1903xxxx789 100,000 VND. Noi dung: chi tieu") == .failure(.noDirection))
    }

    @Test func signedAmountIsNeverABalance() {
        let text = "SD TK 0071000123456 +500,000VND luc 31/12/2026 10:15. ND: thanh toan 200,000 VND"
        let result = parse(text)
        #expect(result != parsed("200000", "VND", .expense))
        #expect(result == .failure(.noAmount))
    }

    @Test func signedAmountAfterBalanceMarkerIsRead() {
        #expect(parse("SD TK 0071xxxx456 +500,000VND luc 10:15") == parsed("500000", "VND", .income))
    }

    @Test func failsAfterAllDigitAccountNumber() {
        #expect(parse("SD TK 0071000123456 +500,000VND luc 10:15") == .failure(.noAmount))
    }

    @Test func doesNotJoinReferenceNumberToAmount() {
        #expect(parse("Thanh toan REF 123 50,000 VND") == .failure(.noAmount))
    }

    @Test func creditCardNameIsNotADirection() {
        #expect(parse("Credit card *1234 payment 100 USD") == parsed("100", "USD", .expense))
    }

    @Test(arguments: ["Thanh toan 1 234 567 VND", "Payment 1 234,56 €", "Debit 5 000 250 đ"])
    func failsOnAmountSplitBySpaces(text: String) {
        #expect(parse(text) == .failure(.noAmount))
    }

    @Test(arguments: [
        "TK 1903xxxx789 100,000 VND ND thanh toan tien nha",
        "TK 1903xxxx789 100,000 VND ND : thanh toan tien nha",
        "TK 1903xxxx789 100,000 VND. ND: thanh toan tien nha",
    ])
    func bareNdStartsMemo(text: String) {
        #expect(parse(text) == .failure(.noDirection))
    }

    @Test func signedAmountWithMemoAfterBareNd() {
        let text = "TK 1903xxxx789 -100,000 VND ND thanh toan tien nha ghi co"
        #expect(parse(text) == parsed("100000", "VND", .expense))
    }

    @Test func failsOnUnknownCurrencyAfterSeveralSpaces() {
        #expect(parse("-50  GBP") == .failure(.noAmount))
    }

    @Test func failsAfterMaskedAccountGroupOfDigits() {
        #expect(parse("Thanh toan TK 1903 xxxx 789 100,000 VND") == .failure(.noAmount))
    }

    @Test(arguments: [
        "Thanh toan VND 1 234 567", "Payment EUR 1 234,56", "Payment €1 234,56",
        "Payment 1\u{2009}234,56 €", "Payment 1\u{2007}234,56 €", "Payment 1\u{202F}234,56 €",
    ])
    func failsNextToOtherDigitGroups(text: String) {
        #expect(parse(text) == .failure(.noAmount))
    }

    @Test func failsOnApostropheGroupedAmount() {
        let result = NotificationTransactionParser.parse(
            "Payment 1'234.50 CHF", defaultCurrency: "VND", knownCurrencies: known.union(["CHF"]))
        #expect(result == .failure(.noAmount))
    }

    @Test func failsOnCurlyApostropheGroupedAmount() {
        let result = NotificationTransactionParser.parse(
            "Payment 1’234.50 CHF", defaultCurrency: "VND", knownCurrencies: known.union(["CHF"]))
        #expect(result == .failure(.noAmount))
    }

    @Test func readsCodeAfterSeveralSpaces() {
        #expect(parse("-50  USD") == parsed("50", "USD", .expense))
    }

    @Test func readsSymbolAfterSeveralSpaces() {
        #expect(parse("-50  €") == parsed("50", "EUR", .expense))
    }

    @Test func readsCodeBeforeSign() {
        #expect(parse("Payment USD -50") == parsed("50", "USD", .expense))
    }

    @Test func readsCodeBeforeSignAfterSeveralSpaces() {
        #expect(parse("USD  -50") == parsed("50", "USD", .expense))
    }

    @Test func failsAfterDottedDate() {
        #expect(parse("Thanh toan 31.12.2026 25,00 EUR") == .failure(.noAmount))
    }

    @Test(arguments: [
        "Payment (EUR 1 234,56)", "Payment (1 234,56 EUR)", "Payment −1 234,56 €",
        "Thanh toan VND 1 234 567;", "Payment [EUR 1 234,56]", "Thanh toan VND 1 234 567\"",
        "Thanh toan VND 1 234 567”", "Payment \"1 234,56 €\"", "Payment “1 234,56 €”",
        "Amount:1 234,56 EUR", "Betrag:1 234,56 €", "Payment 1 – 234,56 €", "Payment 1 - 234,56 €",
        "Payment 1/234,56 €", "Payment 1;234,56 €", "Payment 1\u{200B}234,56 €", "Payment 1\u{00A0}234,56 €",
        "Payment 1\u{3000}234,56 €", "Payment １ 234,56 €", "Payment EUR 1 234,56/", "Payment -1/234,56 €",
        "Thanh toan 31/12 100,000 VND", "Thanh toan Ref 123: 500 VND",
    ])
    func failsNextToPunctuatedDigitGroups(text: String) {
        #expect(parse(text) == .failure(.noAmount))
    }

    @Test func readsUnicodeMinusSign() {
        #expect(parse("−50 € thanh toan") == parsed("50", "EUR", .expense))
    }

    @Test func readsUnicodeMinusSignBeforeCode() {
        #expect(parse("Payment USD −50") == parsed("50", "USD", .expense))
    }

    @Test func unicodeMinusConflictsWithPlus() {
        #expect(parse("TK 1903xxxx789 +100,000 VND −100,000 VND") == .failure(.conflictingDirection))
    }

    @Test func codeOnNextLineIsNotTheCurrency() {
        let result = parse("-50\nUSD")
        #expect(result != parsed("50", "USD", .expense))
        #expect(result == .failure(.noAmount))
    }

    @Test(arguments: [
        "USD\n-50", "-50\n€", "-50\r\nUSD", "-50\u{2028}USD", "-50\u{2029}USD", "€\n-50",
        "Thanh toan VND\n100 USD",
    ])
    func failsOnMarkerFromAnotherLine(text: String) {
        #expect(parse(text) == .failure(.noAmount))
    }

    @Test func readsAmountWithMarkerOnSameLine() {
        #expect(parse("Payment\n-50 USD\nSTORE") == parsed("50", "USD", .expense))
    }

    @Test func readsCreditWithBalanceOnNextLine() {
        let text = "TK 1903xxxx789 +5,000,000 VND\r\nSD: 12,345,678 VND"
        #expect(parse(text) == parsed("5000000", "VND", .income))
    }

    @Test func readsAmountInBrackets() {
        #expect(parse("Payment (12.50 USD)") == parsed("12.50", "USD", .expense))
    }

    @Test func readsAmountAfterLabelWithColon() {
        #expect(parse("Thanh toan. So tien: 100,000 VND") == parsed("100000", "VND", .expense))
    }

    @Test(arguments: [
        "Payment Amount=1 234,56 EUR", "Payment-1 234,56 €", "Amt.1 234,56 EUR", "Betrag;1 234,56 €",
        "Payment#1 234,56 EUR", "€1 234,56 thanh toan", "Thanh toan 1 234,56€",
    ])
    func failsAfterLabelJoinedToDigitGroup(text: String) {
        #expect(parse(text) == .failure(.noAmount))
    }

    @Test func readsAttachedCodeBeforeDateAndTime() {
        let text = "TK 0xxx123 GD: +500,000VND 31/12/26 10:15 SD: 1,234,567VND"
        #expect(parse(text) == parsed("500000", "VND", .income))
    }

    @Test func readsAttachedCodeBeforeTime() {
        #expect(parse("-120,000VND 10:15 thanh toan") == parsed("120000", "VND", .expense))
    }
}
