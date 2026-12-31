import SwiftUI

@MainActor
struct DebtScreens {
    let reader: LocalReader
    let debts: DebtRepository

    func form() -> DebtFormView {
        DebtFormView(model: DebtFormModel(reader: reader, repository: debts))
    }

    func repayment(_ balance: DebtBalance) -> RepaymentView {
        RepaymentView(model: RepaymentModel(balance: balance, reader: reader, repository: debts))
    }

    func history(personId: String) -> DebtHistoryView {
        DebtHistoryView(model: DebtHistoryModel(personId: personId, reader: reader, repository: debts))
    }

    func list() -> DebtListView {
        DebtListView(
            model: DebtListModel(reader: reader), form: form, repayment: repayment, history: history)
    }
}
