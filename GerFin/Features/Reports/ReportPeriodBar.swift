import SwiftUI

struct ReportPeriodBar: View {
    let title: String
    let canGoBack: Bool
    let canGoNext: Bool
    let onPrevious: () -> Void
    let onNext: () -> Void
    let onPick: () -> Void

    var body: some View {
        HStack {
            Button(action: onPrevious) {
                Image(systemName: "chevron.left")
                    .frame(minWidth: 44, minHeight: 44)
            }
            .disabled(!canGoBack)
            .accessibilityLabel(Text("reports.period.previous"))
            .accessibilityIdentifier("reports.period.previous")
            Spacer()
            Button(action: onPick) {
                HStack(spacing: 6) {
                    Text(title)
                        .font(.headline)
                    Image(systemName: "chevron.down")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(AppColors.primary)
                }
                .frame(minHeight: 44)
            }
            .accessibilityLabel(Text(title))
            .accessibilityHint(Text("reports.period.open"))
            .accessibilityIdentifier("reports.period.title")
            Spacer()
            Button(action: onNext) {
                Image(systemName: "chevron.right")
                    .frame(minWidth: 44, minHeight: 44)
            }
            .disabled(!canGoNext)
            .accessibilityLabel(Text("reports.period.next"))
            .accessibilityIdentifier("reports.period.next")
        }
        .buttonStyle(.borderless)
    }
}
