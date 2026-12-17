import Foundation

enum TransactionSheetMode: String, CaseIterable, Hashable {
    case expense, income, transfer

    var transactionType: TransactionType? {
        switch self {
        case .expense: .expense
        case .income: .income
        case .transfer: nil
        }
    }

    var title: LocalizedStringResource {
        switch self {
        case .expense: "transactions.mode.expense"
        case .income: "transactions.mode.income"
        case .transfer: "transactions.mode.transfer"
        }
    }
}

enum TransactionSheetRoute: Identifiable, Hashable {
    case new(TransactionSheetMode)
    case edit(String)

    var id: String {
        switch self {
        case .new(let mode): "new-\(mode.rawValue)"
        case .edit(let id): "edit-\(id)"
        }
    }
}
