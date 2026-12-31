extension DebtKind {
    var categoryName: String {
        switch self {
        case .lent: "Loan"
        case .repaid: "Debt repayment"
        case .borrowed: "Debt"
        case .collected: "Loan collection"
        }
    }
}

extension CategoryDTO {
    private static let debtKinds: [DebtKind] = [.lent, .borrowed, .collected, .repaid]

    func isDebtCategory(for kind: DebtKind) -> Bool {
        isDefault && userId == nil && type == kind.transactionType.rawValue && name == kind.categoryName
    }

    var isDebtCategory: Bool {
        Self.debtKinds.contains { isDebtCategory(for: $0) }
    }

    @MainActor
    var isSystemCategory: Bool {
        isTransferCategory || isDebtCategory
    }

    static func debtCategory(for kind: DebtKind, in categories: [CategoryDTO]) -> CategoryDTO? {
        categories.first { $0.isDebtCategory(for: kind) }
    }
}
