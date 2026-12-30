import SwiftUI

struct AmountField: View {
    @Binding var text: String
    let currency: String
    let identifier: String
    let focusOnAppear: Bool

    init(text: Binding<String>, currency: String, identifier: String = "transaction.amount", focusOnAppear: Bool = true) {
        _text = text
        self.currency = currency
        self.identifier = identifier
        self.focusOnAppear = focusOnAppear
    }

    private var isWholeOnly: Bool { AmountInput.isWholeOnly(currency: currency) }

    var body: some View {
        VStack(spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                AmountTextField(
                    text: $text, wholeOnly: isWholeOnly, identifier: identifier, focusOnAppear: focusOnAppear)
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
    }
}
