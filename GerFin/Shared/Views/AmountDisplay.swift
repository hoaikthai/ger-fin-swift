import SwiftUI

struct AmountDisplay: View {
    let text: String
    let currency: String
    let isActive: Bool
    let identifier: String
    var label: LocalizedStringKey = "transactions.amount"
    let action: () -> Void

    private var isWholeOnly: Bool { AmountInput.isWholeOnly(currency: currency) }

    private var shownNumber: String {
        text.isEmpty ? AmountInput.display("0") : AmountInput.display(text)
    }

    var body: some View {
        VStack(spacing: 4) {
            Button(action: action) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(AmountInput.symbol(currency: currency))
                        .font(.system(size: 26, weight: .semibold, design: .rounded))
                        .foregroundStyle(.secondary)
                    Text(shownNumber)
                        .font(.system(size: 40, weight: .bold, design: .rounded))
                        .foregroundStyle(text.isEmpty ? Color.secondary : Color.primary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                    if isActive {
                        Rectangle()
                            .fill(AppColors.primary)
                            .frame(width: 2, height: 36)
                            .alignmentGuide(.firstTextBaseline) { $0[.bottom] - 4 }
                    }
                }
                .frame(maxWidth: .infinity)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(label))
            .accessibilityValue(
                Text(Formatters.currency(AmountInput.parse(text, wholeOnly: isWholeOnly) ?? 0, code: currency))
            )
            .accessibilityAddTraits(.isButton)
            .accessibilityIdentifier(identifier)
            if let error = AmountInput.error(for: text, wholeOnly: isWholeOnly) {
                Text(error)
                    .font(.subheadline)
                    .foregroundStyle(AppColors.expense)
            }
        }
    }
}
