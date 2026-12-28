import SwiftUI

@MainActor
struct EventScreens {
    let reader: LocalReader
    let events: EventRepository
    let transactionScreens: TransactionScreens

    func form(_ editing: EventDTO?) -> EventFormView {
        EventFormView(model: EventFormModel(reader: reader, repository: events, editing: editing))
    }

    func detail(_ id: String) -> EventDetailView {
        EventDetailView(
            model: EventDetailModel(eventId: id, reader: reader), form: form,
            sheet: transactionScreens.sheet)
    }

    func list() -> EventListView {
        EventListView(model: EventListModel(reader: reader), form: form, detail: detail)
    }
}
