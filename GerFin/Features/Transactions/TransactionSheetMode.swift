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
