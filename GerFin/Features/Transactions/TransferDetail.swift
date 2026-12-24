import Foundation

@MainActor
struct TransferDetail: Equatable {
    let sourceId: String
    let fromAccountName: String
    let toAccountName: String
    let amount: Decimal
    let currency: String
    let receivedAmount: Decimal
    let receivedCurrency: String
    let date: Date
    let description: String

    static func load(id: String, reader: LocalReader) throws -> TransferDetail? {
        guard let row = try reader.transaction(id: id), let otherId = row.relatedTransactionId,
              let other = try reader.transaction(id: otherId) else { return nil }
        let source = row.type == .expense ? row : other
        let destination = row.type == .expense ? other : row
        let accounts = try reader.all(AccountDTO.self)
        let from = accounts.first { $0.id == source.accountId }
        let to = accounts.first { $0.id == destination.accountId }
        return TransferDetail(sourceId: source.id, fromAccountName: from?.name ?? "", toAccountName: to?.name ?? "",
                              amount: abs(source.amount), currency: from?.currency ?? DashboardViewModel.fallbackCurrency,
                              receivedAmount: abs(destination.amount),
                              receivedCurrency: to?.currency ?? DashboardViewModel.fallbackCurrency,
                              date: source.transactionDate, description: source.description)
    }
}
