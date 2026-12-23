import SwiftUI

@MainActor
struct TransactionScreens {
    let reader: LocalReader
    let repository: TransactionRepository
    var recurring: RecurringRepository?

    func sheet(_ route: TransactionSheetRoute) -> TransactionSheet {
        TransactionSheet(route: route, reader: reader, repository: repository, recurring: recurring)
    }

    func list() -> TransactionListView {
        TransactionListView(model: TransactionListModel(reader: reader, repository: repository), sheet: sheet)
    }
}
