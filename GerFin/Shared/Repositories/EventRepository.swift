import Foundation

@MainActor
final class EventRepository {
    enum RepositoryError: Error, Equatable {
        case notFound
    }

    enum EventDatesChange: Equatable {
        case set(start: Date, end: Date)
        case clear
    }

    struct Edit {
        var name: String? = nil
        var dates: EventDatesChange? = nil
        var isArchived: Bool? = nil
        var icon: String? = nil
    }

    private let store: LocalStore
    private let writer: ChangeWriter
    private let transactions: TransactionRepository
    private let makeId: () -> String

    init(
        store: LocalStore, writer: ChangeWriter, transactions: TransactionRepository,
        makeId: @escaping () -> String = TransactionRepository.newId
    ) {
        self.store = store
        self.writer = writer
        self.transactions = transactions
        self.makeId = makeId
    }

    @discardableResult
    func create(name: String, startDate: Date?, endDate: Date?, isArchived: Bool, icon: String) throws -> EventDTO {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let row = EventDTO(id: makeId(), name: trimmed, startDate: startDate, endDate: endDate, isArchived: isArchived, icon: icon)
        var body: [String: JSONValue] = [
            "name": .string(trimmed), "isArchived": .bool(isArchived), "icon": .string(icon),
        ]
        if let startDate { body["startDate"] = .date(startDate) }
        if let endDate { body["endDate"] = .date(endDate) }
        try writer.create(row, body: .object(body))
        return row
    }

    func update(_ id: String, _ edit: Edit) throws {
        var row = try liveRow(id)
        var changes: [String: JSONValue] = [:]
        if let name = edit.name {
            let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
            row.name = trimmed
            changes["name"] = .string(trimmed)
        }
        switch edit.dates {
        case .set(let start, let end):
            row.startDate = start
            row.endDate = end
            changes["startDate"] = .date(start)
            changes["endDate"] = .date(end)
            changes["clearDates"] = .bool(false)
        case .clear:
            row.startDate = nil
            row.endDate = nil
            changes["startDate"] = .null
            changes["endDate"] = .null
            changes["clearDates"] = .bool(true)
        case nil:
            break
        }
        if let isArchived = edit.isArchived {
            row.isArchived = isArchived
            changes["isArchived"] = .bool(isArchived)
        }
        if let icon = edit.icon, icon != row.icon {
            row.icon = icon
            changes["icon"] = .string(icon)
        }
        if !changes.isEmpty { try writer.update(row, changes: .object(changes)) }
    }

    func delete(_ id: String) throws {
        _ = try liveRow(id)
        try writer.dropEventFromUnsentTransfers(id)
        for record in try store.records(.transaction) where !record.deletedLocally {
            if try record.decoded(TransactionDTO.self).eventId == id {
                try transactions.update(record.rowId, TransactionRepository.Edit(eventId: .clear))
            }
        }
        try writer.delete(.event, id: id)
    }

    private func liveRow(_ id: String) throws -> EventDTO {
        guard let record = try store.record(.event, id: id), !record.deletedLocally else {
            throw RepositoryError.notFound
        }
        return try record.decoded(EventDTO.self)
    }
}
