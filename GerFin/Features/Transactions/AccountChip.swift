import Foundation

struct AccountChip: Identifiable, Equatable {
    let id: String
    let icon: String
    let name: String
}

struct AccountBalance: Equatable {
    let amount: Decimal
    let currency: String
}
