import SwiftUI

@MainActor
struct TransactionScreens {
    let reader: LocalReader
    let repository: TransactionRepository

    func sheet(_ route: TransactionSheetRoute) -> TransactionSheet {
        TransactionSheet(route: route, reader: reader, repository: repository)
    }
}
