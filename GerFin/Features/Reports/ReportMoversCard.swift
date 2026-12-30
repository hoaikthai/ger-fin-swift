import SwiftUI

struct ReportMoversCard: View {
    let movers: [ReportMover]
    let comparison: String
    let currency: String
    let isIncome: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("reports.movers \(comparison)")
                .font(.headline)
            ForEach(movers) { mover in
                HStack(spacing: 12) {
                    Text(mover.icon ?? EmojiIcon.categoryFallback)
                        .frame(width: 32, height: 32)
                        .background(AppColors.fieldFill, in: Circle())
                        .accessibilityHidden(true)
                    Text(mover.name)
                    Spacer()
                    Text(Formatters.signedCurrency(mover.change, code: currency, positive: mover.change > 0))
                        .foregroundStyle(ReportChangeText.color(isUp: mover.change > 0, isIncome: isIncome))
                }
                .font(.subheadline)
                .frame(minHeight: 44)
                .accessibilityElement(children: .combine)
            }
        }
        .cardStyle()
        .accessibilityIdentifier("reports.movers")
    }
}
