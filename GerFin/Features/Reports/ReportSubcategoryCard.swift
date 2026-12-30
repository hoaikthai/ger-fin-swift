import SwiftUI

struct ReportSubcategoryCard: View {
    let rows: [ReportCategoryRow]
    let parentTotal: Decimal
    let currency: String
    let color: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("reports.detail.bySubcategory")
                .font(.headline)
            ForEach(rows) { row in
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text(row.name)
                            .font(.subheadline.weight(.medium))
                        Spacer()
                        Text(Formatters.currency(row.total, code: currency))
                            .font(.subheadline.weight(.semibold))
                    }
                    Capsule()
                        .fill(color.opacity(0.2))
                        .frame(height: 4)
                        .overlay(alignment: .leading) {
                            GeometryReader { proxy in
                                Capsule()
                                    .fill(color)
                                    .frame(width: proxy.size.width * fraction(row))
                            }
                        }
                }
                .accessibilityElement(children: .combine)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardStyle()
        .accessibilityIdentifier("reports.detail.subcategories")
    }

    private func fraction(_ row: ReportCategoryRow) -> Double {
        guard parentTotal > 0 else { return 0 }
        return min(max((row.total / parentTotal).doubleValue, 0), 1)
    }
}
