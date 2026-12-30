import SwiftUI

struct ReportChoiceTile<Content: View>: View {
    let isPicked: Bool
    let isCurrent: Bool
    let isEnabled: Bool
    let showsDot: Bool
    let identifier: String
    let action: () -> Void
    @ViewBuilder let content: Content

    var body: some View {
        Button(action: action) {
            VStack(spacing: 4) {
                content
                    .foregroundStyle(isPicked ? AppColors.primary : Color.primary)
                if showsDot {
                    Circle()
                        .fill(isCurrent ? AppColors.primary : Color.clear)
                        .frame(width: 5, height: 5)
                }
            }
            .frame(maxWidth: .infinity, minHeight: 52)
            .background(
                RoundedRectangle(cornerRadius: 12)
                    .fill(isPicked ? AppColors.primary.opacity(0.15) : AppColors.fieldFill)
            )
            .overlay {
                if isPicked {
                    RoundedRectangle(cornerRadius: 12).strokeBorder(AppColors.primary, lineWidth: 2)
                }
            }
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
        .opacity(isEnabled ? 1 : 0.35)
        .accessibilityIdentifier(identifier)
    }
}
