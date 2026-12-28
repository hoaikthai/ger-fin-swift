import Foundation

struct EventFigures: Equatable {
    var spent: Decimal = 0
    var income: Decimal = 0
    var transactionCount: Int
    var isApproximate = false

    var net: Decimal { income - spent }

    init(transactions: [TransactionDTO], accounts: [AccountDTO], baseCurrency: String, rates: [String: Double]) {
        let currencies = Dictionary(accounts.map { ($0.id, $0.currency) }, uniquingKeysWith: { first, _ in first })
        let converter = CurrencyConverter(rates: rates)
        transactionCount = transactions.count
        for transaction in transactions where transaction.countsInReports {
            guard let currency = currencies[transaction.accountId],
                let amount = converter.convert(transaction.amount, from: currency, to: baseCurrency)
            else {
                isApproximate = true
                continue
            }
            switch transaction.type {
            case .income: income += amount
            case .expense: spent -= amount
            }
        }
    }
}
