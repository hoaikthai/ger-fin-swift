import SwiftUI

struct BalanceCard: View {
    /// `nil` while setting up (placeholder).
    let netWorth: Figure?
    let monthNet: Decimal?
    let currency: String
    let pendingCount: Int
    @Binding var isHidden: Bool
    let onOpen: () -> Void

    static let maskedText = "••••••"

    var body: some View {
        ZStack(alignment: .topTrailing) {
            Button(action: onOpen) {
                content
            }
            .buttonStyle(.plain)
            .accessibilityHint(Text("accounts.openHint"))
            .accessibilityIdentifier("dashboard.balanceCard")

            Button {
                isHidden.toggle()
            } label: {
                Image(systemName: isHidden ? "eye.slash" : "eye")
                    .font(.body.weight(.medium))
                    .frame(width: 44, height: 44)
                    .background(.white.opacity(0.16), in: Circle())
                    .foregroundStyle(.white)
            }
            .buttonStyle(.plain)
            .padding(.top, 9)
            .padding(.trailing, 38)
            .accessibilityLabel(Text(isHidden ? "dashboard.showBalance" : "dashboard.hideBalance"))
            .accessibilityIdentifier("dashboard.toggleBalance")
        }
    }

    private var netWorthText: String {
        if isHidden { return Self.maskedText }
        return Formatters.currency(
            netWorth?.amount ?? 0, code: currency, approximate: netWorth?.isApproximate ?? false)
    }

    private var monthChangeText: String {
        guard let monthNet else { return "" }
        if isHidden { return Self.maskedText }
        return Formatters.signedCurrency(monthNet, code: currency, positive: monthNet >= 0)
    }

    private var content: some View {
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

            Text(netWorthText)
                .font(.largeTitle.bold())
                .redacted(reason: netWorth == nil ? .placeholder : [])

            if let monthNet {
                Label {
                    Text("dashboard.thisMonthChange \(monthChangeText)")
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
    }
}
