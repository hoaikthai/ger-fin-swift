import Foundation

struct ReportMover: Identifiable, Equatable, Sendable {
    let id: String
    let name: String
    let icon: String?
    let change: Decimal
}
