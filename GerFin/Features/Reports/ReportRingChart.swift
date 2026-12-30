import Charts
import SwiftUI

struct ReportRingChart: View {
    let slices: [ReportSlice]
    let topShare: Double
    let topName: String
    let summary: String

    var body: some View {
        Chart(slices) { slice in
            SectorMark(
                angle: .value(Text("reports.ring.amount"), slice.total.doubleValue),
                innerRadius: .ratio(0.64), angularInset: 1.5
            )
            .cornerRadius(3)
            .foregroundStyle(ReportPalette.color(for: slice.id, in: slices))
        }
        .chartLegend(.hidden)
        .frame(width: 180, height: 180)
        .overlay {
            VStack(spacing: 2) {
                Text(topShare, format: .percent.precision(.fractionLength(0)))
                    .font(.title2.bold())
                Text(topName)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
            }
            .frame(width: 100)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("reports.ring.label"))
        .accessibilityValue(Text(summary))
        .accessibilityIdentifier("reports.ring")
    }
}
