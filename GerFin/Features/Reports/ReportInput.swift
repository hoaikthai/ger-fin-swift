import Foundation

struct ReportInput: Sendable {
    var transactions: [TransactionDTO]
    var categories: [CategoryDTO]
    var accounts: [String: AccountDTO]
    var baseCurrency: String
    var converter: CurrencyConverter
    var type: TransactionType
    var groupsSubcategories: Bool
    var period: ReportPeriod
    var trendSize: TrendSize
    var now: Date
    var calendar: Calendar
}
