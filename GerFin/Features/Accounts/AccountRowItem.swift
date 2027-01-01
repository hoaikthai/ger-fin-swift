import Foundation

struct AccountRowItem: Identifiable, Equatable {
    let id: String
    let name: String
    let icon: String
    let currency: String
    let balance: Decimal
    let status: RowSyncStatus?
}
