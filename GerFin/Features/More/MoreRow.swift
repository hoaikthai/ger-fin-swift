import SwiftUI

struct MoreRow: View {
    let title: LocalizedStringKey
    var subtitle: String?
    let systemName: String
    let tint: Color

    var body: some View {
        HStack(spacing: 12) {
            MoreIcon(systemName: systemName, tint: tint)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                if let subtitle {
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }
}
