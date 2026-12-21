struct CategoryUsage: Equatable, Sendable {
    var transactions = 0
    var recurring = 0
    var budgets = 0
    var children = 0

    var isInUse: Bool { transactions > 0 || recurring > 0 || budgets > 0 || children > 0 }
}
