import SwiftUI

struct BalanceCard: View {
    let netWorth: Figure?
    let monthNet: Decimal?
    let currency: String
    let pendingCount: Int
    @Binding var isHidden: Bool
    let onOpen: () -> Void

    static let maskedText = "••••••"

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            header
            Button(action: onOpen) {
                details
            }
            .buttonStyle(.plain)
            .accessibilityLabel(spokenSummary)
            .accessibilityHint(Text("accounts.openHint"))
            .accessibilityIdentifier("dashboard.balanceCard")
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
    }

    private var header: some View {
        HStack(spacing: 8) {
            Button(action: onOpen) {
                Text("dashboard.totalBalance")
                    .font(.headline.weight(.medium))
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHidden(true)

            Button {
                isHidden.toggle()
            } label: {
                Image(systemName: isHidden ? "eye.slash" : "eye")
                    .font(.body.weight(.medium))
                    .dynamicTypeSize(...DynamicTypeSize.accessibility2)
                    .frame(width: 44, height: 44)
                    .background(.white.opacity(0.16), in: Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(isHidden ? "dashboard.showBalance" : "dashboard.hideBalance"))
            .accessibilityIdentifier("dashboard.toggleBalance")

            Button(action: onOpen) {
                Image(systemName: "chevron.right")
                    .font(.subheadline.weight(.semibold))
                    .opacity(0.85)
                    .frame(minWidth: 24, minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHidden(true)
        }
    }

    private var spokenSummary: Text {
        var summary = isHidden ? Text("dashboard.balanceHiddenSummary") : Text("dashboard.balanceSummary \(netWorthText)")
        if monthNet != nil, !isHidden {
            summary = summary + Text("common.listSeparator") + Text("dashboard.thisMonthChange \(monthChangeText)")
        }
        if pendingCount > 0 {
            summary = summary + Text("common.listSeparator") + Text("sync.pendingCaption \(pendingCount)")
        }
        return summary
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

    private var details: some View {
        VStack(alignment: .leading, spacing: 8) {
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
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}
