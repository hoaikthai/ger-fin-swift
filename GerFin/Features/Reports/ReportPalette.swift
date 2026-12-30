import SwiftUI

enum ReportPalette {
    static let other = Color.gray

    private static let ranked: [Color] = [
        Color(hex: 0x4CAF50), Color(hex: 0x2196F3), Color(hex: 0xFF9800), Color(hex: 0x9C27B0),
        Color(hex: 0x00BCD4), Color(hex: 0xE91E63), Color(hex: 0xFFC107),
    ]

    static func color(forRank rank: Int) -> Color {
        ranked[rank % ranked.count]
    }

    static func color(for id: String, in slices: [ReportSlice]) -> Color {
        guard id != ReportBuilder.otherId, let slice = slices.first(where: { $0.id == id }) else { return other }
        return color(forRank: slice.rank)
    }
}
