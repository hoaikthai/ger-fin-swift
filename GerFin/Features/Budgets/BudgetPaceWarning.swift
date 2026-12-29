import SwiftUI

struct BudgetPaceWarning: View {
    let projectedSpent: Decimal
    let over: Decimal
    let perDay: Decimal?
    let currency: String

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

    private var message: Text {
        let spent = Formatters.currency(projectedSpent, code: currency)
        let overBy = Formatters.currency(over, code: currency)
        if let perDay {
            return Text("budgets.detail.warning \(spent) \(overBy) \(Formatters.currency(perDay, code: currency))")
        }
        return Text("budgets.detail.warningNoAdvice \(spent) \(overBy)")
    }
}
