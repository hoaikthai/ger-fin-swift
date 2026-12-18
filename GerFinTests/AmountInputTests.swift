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
}
