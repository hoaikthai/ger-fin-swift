import SwiftUI

struct AmountField: View {
    @Binding var text: String
    let currency: String
    let identifier: String
    let focusOnAppear: Bool
    @State private var shownText: String
    @FocusState private var isFocused: Bool

    init(text: Binding<String>, currency: String, identifier: String = "transaction.amount", focusOnAppear: Bool = true) {
        _text = text
        self.currency = currency
        self.identifier = identifier
        self.focusOnAppear = focusOnAppear
        _shownText = State(initialValue: text.wrappedValue)
    }

    private var isWholeOnly: Bool { AmountInput.isWholeOnly(currency: currency) }

    var body: some View {
        VStack(spacing: 4) {
            TextField(Formatters.currency(0, code: currency), text: $shownText)
                .font(.system(size: 34, weight: .bold, design: .rounded))
                .multilineTextAlignment(.center)
                .keyboardType(isWholeOnly ? .numberPad : .decimalPad)
                .focused($isFocused)
                .accessibilityIdentifier(identifier)
            if let error = AmountInput.error(for: text, wholeOnly: isWholeOnly) {
                Text(error)
                    .font(.subheadline)
                    .foregroundStyle(AppColors.expense)
            } else {
                Text(Formatters.currency(AmountInput.parse(text, wholeOnly: isWholeOnly) ?? 0, code: currency))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
        .onAppear { if focusOnAppear { isFocused = true } }
        .onChange(of: shownText) { _, typed in
            text = typed
            if shownText != text { shownText = text }
        }
        .onChange(of: text) { _, saved in
            if shownText != saved { shownText = saved }
        }
    }
}
