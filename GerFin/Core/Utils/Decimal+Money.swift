import Foundation

extension Decimal {
    static let maxMoneyMagnitude = Decimal(string: "9999999999999.99")!

    var doubleValue: Double { Double(description) ?? .nan }

    init?(rate: Double) {
        guard rate.isFinite else { return nil }
        self.init(string: String(rate))
    }
}
