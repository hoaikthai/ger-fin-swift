import SwiftUI

struct AmountField: View {
    @Binding var text: String
    let currency: String
    var identifier = "transaction.amount"
    var focusOnAppear = true
    @FocusState private var isFocused: Bool

    private var isWholeOnly: Bool { AmountInput.isWholeOnly(currency: currency) }

    var body: some View {
        VStack(spacing: 4) {
            TextField(Formatters.currency(0, code: currency), text: $text)
                .font(.system(size: 34, weight: .bold, design: .rounded))
                .multilineTextAlignment(.center)
                .keyboardType(isWholeOnly ? .numberPad : .decimalPad)
                .focused($isFocused)
                .accessibilityIdentifier(identifier)
            Text(Formatters.currency(AmountInput.parse(text, wholeOnly: isWholeOnly) ?? 0, code: currency))
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .onAppear { if focusOnAppear { isFocused = true } }
    }
}
