import SwiftUI

@MainActor
struct AccountScreens {
    let reader: LocalReader
    let repository: AccountRepository

    func sheet(_ route: AccountSheetRoute) -> AccountSheet {
        AccountSheet(route: route, reader: reader, repository: repository)
    }

    func list() -> AccountListView {
        AccountListView(model: AccountListModel(reader: reader), sheet: sheet)
    }
}
