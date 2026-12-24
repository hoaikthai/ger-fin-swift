import SwiftUI

struct BalanceCard: View {
    /// `nil` while setting up (placeholder).
    let netWorth: Figure?
    let monthNet: Decimal?
    let currency: String
    let pendingCount: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("dashboard.totalBalance")
                    .font(.headline.weight(.medium))
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.subheadline.weight(.semibold))
                    .opacity(0.85)
                    .accessibilityHidden(true)
            }

            Text(Formatters.currency(netWorth?.amount ?? 0, code: currency, approximate: netWorth?.isApproximate ?? false))
                .font(.largeTitle.bold())
                .redacted(reason: netWorth == nil ? .placeholder : [])

            if let monthNet {
                Label {
                    Text("dashboard.thisMonthChange \(Formatters.signedCurrency(monthNet, code: currency, positive: monthNet >= 0))")
                } icon: {
                    Image(systemName: monthNet >= 0 ? "arrow.up.right" : "arrow.down.right")
                }
                .font(.subheadline)
            }

            if pendingCount > 0 {
                Text("sync.pendingCaption \(pendingCount)")
                    .font(.caption)
                    .opacity(0.85)
            }
        }
        .foregroundStyle(.white)
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            LinearGradient(
                colors: [AppColors.primary, AppColors.primary.opacity(0.8)],
                startPoint: .topLeading, endPoint: .bottomTrailing),
            in: RoundedRectangle(cornerRadius: 12)
        )
        .shadow(color: .black.opacity(0.15), radius: 6, y: 3)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityHint(Text("accounts.openHint"))
        .accessibilityIdentifier("dashboard.balanceCard")
    }
}
