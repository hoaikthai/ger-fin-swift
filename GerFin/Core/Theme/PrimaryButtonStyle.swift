import SwiftUI

struct PrimaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 16)
            .background(
                AppColors.primary.opacity(isEnabled ? (configuration.isPressed ? 0.8 : 1) : 0.6),
                in: RoundedRectangle(cornerRadius: 8)
            )
    }
}
