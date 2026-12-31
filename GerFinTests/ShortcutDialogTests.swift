import Foundation
import Testing

@testable import GerFin

@MainActor
struct ShortcutDialogTests {
    private let row = Fixtures.transaction("tx-1", amount: -120_000, type: .expense, category: "food")

    @Test func addedShowsAmountAndCategory() {
        let text = ShortcutDialog.text(for: .added(row, categoryName: "Food", original: nil), currency: "VND")

        #expect(String(localized: text) == "Added \u{2212}₫120,000 · Food")
    }

    @Test func addedConvertedShowsOriginalAmount() {
        let outcome = ShortcutOutcome.added(
            row, categoryName: "Food", original: ParsedAmount(amount: Fixtures.money("4.80"), currency: "USD"))

        let text = ShortcutDialog.text(for: outcome, currency: "VND")

        #expect(String(localized: text) == "Added \u{2212}₫120,000 (USD 4.80) · Food")
    }

    @Test func alreadyAddedShowsAmount() {
        let text = ShortcutDialog.text(for: .alreadyAdded(row), currency: "VND")

        #expect(String(localized: text) == "Already added: \u{2212}₫120,000")
    }

    @Test func shortcutErrorDescribesItselfWithItsMessage() {
        #expect(ShortcutError.noAmount.errorDescription == ShortcutError.noAmount.message)
    }
}
