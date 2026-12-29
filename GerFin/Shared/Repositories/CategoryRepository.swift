import Foundation

@MainActor
final class CategoryRepository {
    enum RepositoryError: Error, Equatable {
        case notFound
    }

    struct Edit {
        var name: String? = nil
        var type: TransactionType? = nil
        var parentId: String? = nil
        var icon: String? = nil
    }

    private let store: LocalStore
    private let writer: ChangeWriter
    private let makeId: () -> String

    init(store: LocalStore, writer: ChangeWriter, makeId: @escaping () -> String = TransactionRepository.newId) {
        self.store = store
        self.writer = writer
        self.makeId = makeId
    }

    @discardableResult
    func create(name: String, type: TransactionType, parentId: String?, icon: String) throws -> CategoryDTO {
        let row = CategoryDTO(id: makeId(), name: name, type: type.rawValue, parentId: parentId, icon: icon)
        var body: [String: JSONValue] = ["name": .string(name), "type": .string(type.rawValue), "icon": .string(icon)]
        if let parentId { body["parentId"] = .string(parentId) }
        try writer.create(row, body: .object(body))
        return row
    }

    func update(_ id: String, _ edit: Edit) throws {
        guard let record = try store.record(.category, id: id), !record.deletedLocally else {
            throw RepositoryError.notFound
        }
        var row = try record.decoded(CategoryDTO.self)
        var changes: [String: JSONValue] = [:]
        if let name = edit.name, name != row.name {
            row.name = name
            changes["name"] = .string(name)
        }
        if let type = edit.type, type.rawValue != row.type {
            row.type = type.rawValue
            changes["type"] = .string(type.rawValue)
        }
        if let parentId = edit.parentId {
            if parentId.isEmpty {
                if row.parentId != nil {
                    row.parentId = nil
                    changes["parentId"] = try hasUnsentCreate(id) ? .null : .string("")
                }
            } else if parentId != row.parentId {
                row.parentId = parentId
                changes["parentId"] = .string(parentId)
            }
        }
        if let icon = edit.icon, icon != row.icon {
            row.icon = icon
            changes["icon"] = .string(icon)
        }
        if !changes.isEmpty { try writer.update(row, changes: .object(changes)) }
    }

    func delete(_ id: String) throws {
        try writer.delete(.category, id: id)
    }

    private func hasUnsentCreate(_ id: String) throws -> Bool {
        guard let last = try store.changes(forRow: id).last else { return false }
        return last.isUnsent && last.changeKind == .create
    }
}
