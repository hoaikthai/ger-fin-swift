import Testing

@testable import GerFin

struct AmountEditTests {
    private func type(_ keys: [String], wholeOnly: Bool) -> AmountEdit {
        var current = AmountEdit(raw: "", display: "", caret: 0)
        for key in keys {
            if let next = AmountEdit.make(
                display: current.display, range: current.caret..<current.caret, replacement: key, wholeOnly: wholeOnly)
            {
                current = next
            }
        }
        return current
    }

    @Test func typingGroupsLiveAndKeepsEveryDigit() {
        let edit = type(["1", "0", "0", "0", "0", "0", "0"], wholeOnly: true)
        #expect(edit.raw == "1000000")
        #expect(edit.display == "1,000,000")
        #expect(edit.caret == 9)
    }

    @Test func typingADecimalAmount() {
        let edit = type(["1", "2", "5", "0", ".", "5"], wholeOnly: false)
        #expect(edit.raw == "1250.5")
        #expect(edit.display == "1,250.5")
        #expect(edit.caret == 7)
    }

    @Test func commaKeyIsTheDecimalPointForDecimalCurrencies() {
        let edit = type(["1", "2", ",", "5"], wholeOnly: false)
        #expect(edit.raw == "12.5")
        #expect(edit.display == "12.5")
    }

    @Test func separatorKeysDoNothingForWholeCurrencies() {
        #expect(AmountEdit.make(display: "12", range: 2..<2, replacement: ".", wholeOnly: true) == nil)
        #expect(AmountEdit.make(display: "12", range: 2..<2, replacement: ",", wholeOnly: true) == nil)
    }

    @Test func rejectsASecondSeparatorAndAThirdDecimal() {
        #expect(AmountEdit.make(display: "12.5", range: 4..<4, replacement: ".", wholeOnly: false) == nil)
        #expect(AmountEdit.make(display: "12.55", range: 5..<5, replacement: "1", wholeOnly: false) == nil)
    }

    @Test func rejectsDigitsAboveTheMoneyMaximum() {
        let full = AmountInput.display(String(repeating: "9", count: AmountInput.maxIntegerDigits))
        #expect(AmountEdit.make(display: full, range: full.count..<full.count, replacement: "9", wholeOnly: true) == nil)
    }

    @Test func insertingInTheMiddleKeepsTheCaretAfterTheDigit() {
        let edit = AmountEdit.make(display: "1,250", range: 1..<1, replacement: "9", wholeOnly: true)
        #expect(edit == AmountEdit(raw: "19250", display: "19,250", caret: 2))
    }

    @Test func deletingADigitRegroups() {
        let edit = AmountEdit.make(display: "1,250", range: 4..<5, replacement: "", wholeOnly: true)
        #expect(edit == AmountEdit(raw: "125", display: "125", caret: 3))
    }

    @Test func backspaceOnAGroupSeparatorDeletesTheDigitBeforeIt() {
        let edit = AmountEdit.make(display: "1,250", range: 1..<2, replacement: "", wholeOnly: true)
        #expect(edit == AmountEdit(raw: "250", display: "250", caret: 0))
    }

    @Test func deletingEverything() {
        let edit = AmountEdit.make(display: "1,250", range: 0..<5, replacement: "", wholeOnly: true)
        #expect(edit == AmountEdit(raw: "", display: "", caret: 0))
    }

    @Test func pastingGroupedDigits() {
        let edit = AmountEdit.make(display: "", range: 0..<0, replacement: "1,250,000", wholeOnly: true)
        #expect(edit == AmountEdit(raw: "1250000", display: "1,250,000", caret: 9))
    }

    @Test func pastingReplacesASelection() {
        let edit = AmountEdit.make(display: "1,250", range: 0..<5, replacement: "42.5", wholeOnly: false)
        #expect(edit == AmountEdit(raw: "42.5", display: "42.5", caret: 4))
    }
}
