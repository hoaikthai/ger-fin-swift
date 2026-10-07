import SwiftUI

struct BalanceCard: View {
    let state: LoadState<NetWorth>
    let monthNet: Double?
    let currency: String
    let retry: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("dashboard.totalBalance")
                .font(.headline.weight(.medium))

            if let message = state.errorMessage {
                InlineErrorView(message: message, retry: retry)
                    .tint(.white)
            } else {
                Text(Formatters.currency(state.value?.total ?? 0, code: currency))
                    .font(.system(size: 32, weight: .bold))
                    .redacted(reason: state.isPlaceholder ? .placeholder : [])

                if let monthNet {
                    Label {
                        Text("dashboard.thisMonthChange \(Formatters.signedCurrency(monthNet, code: currency, positive: monthNet >= 0))")
                    } icon: {
                        Image(systemName: monthNet >= 0 ? "arrow.up.right" : "arrow.down.right")
                    }
                    .font(.subheadline)
                }
            }
        }
        .foregroundStyle(.white)
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            LinearGradient(colors: [AppColors.primary, AppColors.primary.opacity(0.8)],
                           startPoint: .topLeading, endPoint: .bottomTrailing),
            in: RoundedRectangle(cornerRadius: 12)
        )
        .shadow(color: .black.opacity(0.15), radius: 6, y: 3)
    }
}
