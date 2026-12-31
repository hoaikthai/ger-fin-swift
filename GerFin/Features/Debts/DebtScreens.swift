import SwiftUI

@MainActor
struct DebtScreens {
    let reader: LocalReader
    let debts: DebtRepository

    func list() -> DebtListView {
        DebtListView(model: DebtListModel(reader: reader))
    }
}
