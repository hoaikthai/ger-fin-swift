import Foundation
import Testing

@testable import GerFin

struct AmountInputTests {
    @Test func vndIsWholeOnly() {
        #expect(AmountInput.isWholeOnly(currency: "vnd"))
        #expect(!AmountInput.isWholeOnly(currency: "USD"))
    }

    @Test func parsesWholeNumbers() {
        #expect(AmountInput.parse("45000", wholeOnly: true) == 45_000)
    }

    @Test func acceptsDotOrCommaDecimals() {
        #expect(AmountInput.parse("12.5", wholeOnly: false) == 12.5)
        #expect(AmountInput.parse("12,5", wholeOnly: false) == 12.5)
    }

    @Test func sanitizeKeepsFirstSeparatorAndTwoDecimals() {
        #expect(AmountInput.sanitize("1.2.3", wholeOnly: false) == "1.23")
        #expect(AmountInput.sanitize("1,234", wholeOnly: false) == "1,23")
        #expect(AmountInput.sanitize("12a3", wholeOnly: false) == "123")
    }

    @Test func wholeOnlyDropsDecimalPart() {
        #expect(AmountInput.sanitize("45000,75", wholeOnly: true) == "45000")
    }

    @Test func rejectsZeroAndBareSeparators() {
        for text in ["", "0", "0.00", ".", ","] {
            #expect(AmountInput.parse(text, wholeOnly: false) == nil)
        }
    }

    @Test func rejectsNonFiniteAmounts() {
        #expect(AmountInput.parse(String(repeating: "9", count: 400), wholeOnly: true) == nil)
    }

    @Test func formatsMagnitudeForTheTextField() {
        #expect(AmountInput.format(45_000, wholeOnly: true) == "45000")
        #expect(AmountInput.format(12.5, wholeOnly: false) == "12.5")
        #expect(AmountInput.format(400, wholeOnly: false) == "400")
        #expect(AmountInput.format(12.34, wholeOnly: false) == "12.34")
    }

    @Test func rejectsAmountsAboveTheLimit() {
        let tooLarge = String(localized: "validation.amount.tooLarge")
        #expect(tooLarge != "validation.amount.tooLarge")
        #expect(AmountInput.parse("10000000000000", wholeOnly: true) == nil)
        #expect(AmountInput.error(for: "10000000000000", wholeOnly: true) == tooLarge)
        #expect(AmountInput.error(for: String(repeating: "9", count: 400), wholeOnly: true) == tooLarge)
        #expect(AmountInput.parse("9999999999999.99", wholeOnly: false) == Decimal(string: "9999999999999.99"))
        #expect(AmountInput.error(for: "9999999999999.99", wholeOnly: false) == nil)
        #expect(AmountInput.error(for: "", wholeOnly: false) == nil)
    }

    @Test func parsesDecimalTextExactly() {
        #expect(AmountInput.parse("0.1", wholeOnly: false) == Decimal(string: "0.1"))
        #expect(AmountInput.parse("12345678901,23", wholeOnly: false) == Decimal(string: "12345678901.23"))
    }

    @Test func displayGroupsTheIntegerPart() {
        #expect(AmountInput.display("1250000") == "1,250,000")
        #expect(AmountInput.display("1250.5") == "1,250.5")
        #expect(AmountInput.display("1250.") == "1,250.")
        #expect(AmountInput.display("") == "")
        #expect(AmountInput.display("125") == "125")
    }

    @Test func digitReplacesALeadingZero() {
        #expect(AmountInput.applying(.digit(5), to: "0", wholeOnly: true) == "5")
        #expect(AmountInput.applying(.digit(5), to: "12", wholeOnly: true) == "125")
        #expect(AmountInput.applying(.digit(5), to: "0.", wholeOnly: false) == "0.5")
    }

    @Test func thousandAppendsThreeZeros() {
        #expect(AmountInput.applying(.thousand, to: "25", wholeOnly: true) == "25000")
        for raw in ["", "0", "2.5"] {
            #expect(AmountInput.applying(.thousand, to: raw, wholeOnly: true) == raw)
        }
    }

    @Test func decimalKey() {
        #expect(AmountInput.applying(.decimal, to: "", wholeOnly: false) == "0.")
        #expect(AmountInput.applying(.decimal, to: "12", wholeOnly: false) == "12.")
        #expect(AmountInput.applying(.decimal, to: "12", wholeOnly: true) == "12")
        #expect(AmountInput.applying(.decimal, to: "1.2", wholeOnly: false) == "1.2")
    }

    @Test func keepsAtMostTwoDecimals() {
        #expect(AmountInput.applying(.digit(9), to: "1.25", wholeOnly: false) == "1.25")
    }

    @Test func deleteDropsTheLastCharacter() {
        #expect(AmountInput.applying(.delete, to: "125", wholeOnly: true) == "12")
        #expect(AmountInput.applying(.delete, to: "", wholeOnly: true) == "")
    }

    @Test func capsTheIntegerPartAtTheMoneyMaximum() {
        let thirteen = String(repeating: "9", count: 13)
        #expect(AmountInput.applying(.digit(1), to: thirteen, wholeOnly: true) == thirteen)
        let eleven = String(repeating: "9", count: 11)
        #expect(AmountInput.applying(.thousand, to: eleven, wholeOnly: true) == eleven)
        let ten = String(repeating: "9", count: 10)
        #expect(AmountInput.applying(.thousand, to: ten, wholeOnly: true) == ten + "000")
        #expect(AmountInput.applying(.digit(1), to: thirteen + ".9", wholeOnly: false) == thirteen + ".91")
        #expect(AmountInput.error(for: thirteen + ".99", wholeOnly: false, locale: Locale(identifier: "en_US")) == nil)
    }

    @Test func padLayoutHasTwelveKeys() {
        let whole = NumberPadKey.layout(wholeOnly: true)
        let decimal = NumberPadKey.layout(wholeOnly: false)
        #expect(whole.count == 12)
        #expect(whole[9] == .thousand)
        #expect(decimal[9] == .decimal)
        #expect(whole[10] == .digit(0))
        #expect(whole[11] == .delete)
        #expect(Array(whole[0..<9]) == (1...9).map { NumberPadKey.digit($0) })
    }

    @Test func rawFromEditingKeepsTypedDigits() {
        #expect(AmountInput.raw(fromEditing: "1000000", wholeOnly: true) == "1000000")
        #expect(AmountInput.raw(fromEditing: "12a5", wholeOnly: true) == "125")
        #expect(AmountInput.raw(fromEditing: "12.345", wholeOnly: false) == "12.34")
        #expect(AmountInput.raw(fromEditing: "12.5", wholeOnly: true) == "12")
    }

    @Test func rawFromEditingMapsCommaToDecimalPoint() {
        #expect(AmountInput.raw(fromEditing: "1250,", wholeOnly: false) == "1250.")
        #expect(AmountInput.raw(fromEditing: "12,5", wholeOnly: false) == "12.5")
        #expect(AmountInput.raw(fromEditing: "1250,", wholeOnly: true) == "1250")
    }

    @Test func rawFromEditingRemovesPastedGrouping() {
        #expect(AmountInput.raw(fromEditing: "1,250,000", wholeOnly: true) == "1250000")
        #expect(AmountInput.raw(fromEditing: "1,250", wholeOnly: true) == "1250")
        #expect(AmountInput.raw(fromEditing: "1,250", wholeOnly: false) == "1.25")
        #expect(AmountInput.raw(fromEditing: "1,250.5", wholeOnly: false) == "1250.5")
    }

    @Test func symbolForCurrency() {
        #expect(AmountInput.symbol(currency: "VND") == "\u{20AB}")
        #expect(AmountInput.symbol(currency: "vnd") == "\u{20AB}")
        #expect(AmountInput.symbol(currency: "usd") == "USD")
    }
}
