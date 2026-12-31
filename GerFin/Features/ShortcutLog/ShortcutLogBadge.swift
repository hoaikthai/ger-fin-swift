import SwiftUI

struct ShortcutLogBadge: View {
    let result: ShortcutRunEntry.Result

    var body: some View {
        Image(systemName: systemName)
            .font(.caption.weight(.bold))
            .foregroundStyle(tint)
            .frame(width: 28, height: 28)
            .background(tint.opacity(0.18), in: Circle())
            .accessibilityHidden(true)
    }

    private var systemName: String {
        switch result {
        case .added: "checkmark"
        case .alreadyAdded: "equal"
        case .failed: "exclamationmark"
        }
    }

    private var tint: Color {
        switch result {
        case .added: AppColors.accent
        case .alreadyAdded: .secondary
        case .failed: .orange
        }
    }
}
