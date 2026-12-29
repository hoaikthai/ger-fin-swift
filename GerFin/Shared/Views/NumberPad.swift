import SwiftUI

struct NumberPad: View {
    let wholeOnly: Bool
    let onKey: (NumberPadKey) -> Void

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 8), count: 3)

    var body: some View {
        LazyVGrid(columns: columns, spacing: 8) {
            ForEach(NumberPadKey.layout(wholeOnly: wholeOnly), id: \.self) { key in
                Button {
                    onKey(key)
                } label: {
                    label(for: key)
                        .frame(maxWidth: .infinity)
                        .frame(height: 52)
                        .background(fill(for: key), in: RoundedRectangle(cornerRadius: 10))
                        .contentShape(RoundedRectangle(cornerRadius: 10))
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier(Self.identifier(for: key))
            }
        }
        .padding(8)
        .background(AppColors.padPanel)
        .overlay(alignment: .top) { Divider() }
    }

    @ViewBuilder
    private func label(for key: NumberPadKey) -> some View {
        switch key {
        case .digit(let digit):
            Text(verbatim: "\(digit)")
                .font(.system(size: 24, weight: .medium, design: .rounded))
                .foregroundStyle(.primary)
        case .thousand:
            Text("transactions.thousand")
                .font(.system(size: 22, weight: .bold, design: .rounded))
                .foregroundStyle(AppColors.primary)
        case .decimal:
            Text(verbatim: ".")
                .font(.system(size: 24, weight: .bold, design: .rounded))
                .foregroundStyle(.primary)
        case .delete:
            Image(systemName: "delete.left")
                .font(.system(size: 20, weight: .medium))
                .foregroundStyle(.primary)
                .accessibilityLabel(Text("common.delete"))
        }
    }

    private func fill(for key: NumberPadKey) -> Color {
        switch key {
        case .digit, .decimal: AppColors.padKey
        case .thousand: AppColors.primary.opacity(0.18)
        case .delete: Color.primary.opacity(0.06)
        }
    }

    static func identifier(for key: NumberPadKey) -> String {
        switch key {
        case .digit(let digit): "numberPad.\(digit)"
        case .thousand: "numberPad.thousand"
        case .decimal: "numberPad.decimal"
        case .delete: "numberPad.delete"
        }
    }
}
