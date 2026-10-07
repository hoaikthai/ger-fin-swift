import Foundation

struct NetWorth: Decodable, Equatable, Sendable {
    let total: Double
    let baseCurrency: String
}

struct CashFlowSummary: Decodable, Equatable, Sendable {
    let income: Double
    let expense: Double
    let net: Double
}

struct CashFlow: Decodable, Equatable, Sendable {
    let actual: CashFlowSummary
}
