import SwiftUI

struct BudgetPaceWarning: View {
    let projectedSpent: Decimal
    let over: Decimal
    let perDay: Decimal?
    let currency: String
    var approximate = false

    var body: some View {
        Label {
            message
                .font(.subheadline)
                .fixedSize(horizontal: false, vertical: true)
        } icon: {
            Image(systemName: "exclamationmark.triangle")
                .foregroundStyle(AppColors.expense)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(AppColors.expense.opacity(0.15), in: RoundedRectangle(cornerRadius: 12))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("budgets.detail.warning")
    }

    var amounts: (spent: String, over: String, perDay: String?) {
        (format(projectedSpent), format(over), perDay.map(format))
    }

    private var message: Text {
        let amounts = amounts
        if let perDay = amounts.perDay {
            return Text("budgets.detail.warning \(amounts.spent) \(amounts.over) \(perDay)")
        }
        return Text("budgets.detail.warningNoAdvice \(amounts.spent) \(amounts.over)")
    }

    private func format(_ amount: Decimal) -> String {
        Formatters.currency(amount, code: currency, approximate: approximate)
    }
}
