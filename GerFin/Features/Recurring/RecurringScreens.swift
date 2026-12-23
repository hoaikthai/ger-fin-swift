import SwiftUI

@MainActor
struct RecurringScreens {
    let reader: LocalReader
    let recurring: RecurringRepository

    func form(_ id: String) -> RecurringFormView {
        RecurringFormView(model: RecurringFormModel(reader: reader, repository: recurring, editingId: id))
    }

    func list() -> RecurringListView {
        RecurringListView(model: RecurringListModel(reader: reader), form: form)
    }
}
