import SwiftUI

struct ReportStepperRow: View {
    let title: String
    let canGoBack: Bool
    let canGoNext: Bool
    let onPrevious: () -> Void
    let onNext: () -> Void

    var body: some View {
        HStack {
            Button(action: onPrevious) {
                Image(systemName: "chevron.left")
                    .frame(minWidth: 44, minHeight: 44)
            }
            .disabled(!canGoBack)
            .accessibilityLabel(Text("reports.sheet.previous"))
            .accessibilityIdentifier("reports.sheet.previous")
            Spacer()
            Text(title)
                .font(.headline)
                .accessibilityIdentifier("reports.sheet.stepperTitle")
            Spacer()
            Button(action: onNext) {
                Image(systemName: "chevron.right")
                    .frame(minWidth: 44, minHeight: 44)
            }
            .disabled(!canGoNext)
            .accessibilityLabel(Text("reports.sheet.next"))
            .accessibilityIdentifier("reports.sheet.next")
        }
        .buttonStyle(.borderless)
    }
}
