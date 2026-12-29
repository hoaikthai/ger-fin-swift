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
        _shownText = State(initialValue: AmountInput.display(text.wrappedValue))
    }

    private var isWholeOnly: Bool { AmountInput.isWholeOnly(currency: currency) }

    var body: some View {
        VStack(spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                TextField(AmountInput.display("0"), text: $shownText)
                    .font(.system(size: 34, weight: .bold, design: .rounded))
                    .multilineTextAlignment(.center)
                    .keyboardType(isWholeOnly ? .numberPad : .decimalPad)
                    .focused($isFocused)
                    .accessibilityIdentifier(identifier)
                Text(AmountInput.symbol(currency: currency))
                    .font(.system(size: 22, weight: .semibold, design: .rounded))
                    .foregroundStyle(.secondary)
            }
            if let error = AmountInput.error(for: text, wholeOnly: isWholeOnly) {
                Text(error)
                    .font(.subheadline)
                    .foregroundStyle(AppColors.expense)
            }
        }
        .onAppear { if focusOnAppear { isFocused = true } }
        .onChange(of: isFocused) { _, focused in
            let shown = focused ? text : AmountInput.display(text)
            if shownText != shown { shownText = shown }
        }
        .onChange(of: shownText) { _, typed in
            let raw = isFocused ? AmountInput.raw(fromEditing: typed, wholeOnly: isWholeOnly) : text
            if text != raw { text = raw }
            if isFocused, shownText != raw { shownText = raw }
        }
        .onChange(of: text) { _, saved in
            if isFocused {
                if AmountInput.raw(fromEditing: shownText, wholeOnly: isWholeOnly) != saved { shownText = saved }
            } else if shownText != AmountInput.display(saved) {
                shownText = AmountInput.display(saved)
            }
        }
    }
}
