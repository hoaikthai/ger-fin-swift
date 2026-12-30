import SwiftUI

struct ReportCategoryRowView: View {
    let row: ReportCategoryRow
    let color: Color
    let currency: String
    let comparison: String
    let isIncome: Bool

    private var amount: String { Formatters.currency(row.total, code: currency) }
    private var shareText: String { row.share.formatted(.percent.precision(.fractionLength(0))) }

    var body: some View {
        HStack(spacing: 12) {
            Text(row.icon ?? EmojiIcon.categoryFallback)
                .frame(width: 36, height: 36)
                .background(color.opacity(0.2), in: Circle())
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(row.name)
                        .font(.subheadline.weight(.medium))
                    Spacer()
                    Text(amount)
                        .font(.subheadline.weight(.semibold))
                }
                Capsule()
                    .fill(color.opacity(0.2))
                    .frame(height: 4)
                    .overlay(alignment: .leading) {
                        GeometryReader { proxy in
                            Capsule()
                                .fill(color)
                                .frame(width: proxy.size.width * min(max(row.share, 0), 1))
                        }
                    }
                HStack {
                    Text(shareText)
                    Spacer()
                    ReportChangeText(change: row.change, comparison: comparison, isIncome: isIncome)
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }
            Image(systemName: "chevron.right")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.tertiary)
                .accessibilityHidden(true)
        }
        .frame(minHeight: 44)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Text(spoken))
    }

    private var spoken: String {
        let base = String(localized: "reports.row.spoken \(row.name) \(amount) \(shareText)")
        guard let change = ReportChangeText.spoken(change: row.change, comparison: comparison) else { return base }
        return "\(base), \(change)"
    }
}
