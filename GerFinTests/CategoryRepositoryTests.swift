import Foundation
import Testing

@testable import GerFin

@MainActor
struct CategoryRepositoryTests {
    let store: LocalStore
    let repository: CategoryRepository

    init() throws {
        store = try Fixtures.store()
        var counter = 0
        repository = CategoryRepository(
            store: store, writer: ChangeWriter(store: store),
            makeId: {
                counter += 1
                return "id-\(counter)"
            })
    }

    private func stored(_ id: String) throws -> CategoryDTO {
        try #require(try store.record(.category, id: id)).decoded(CategoryDTO.self)
    }

    private func payloadKeys(_ payload: JSONValue) -> Set<String> {
        guard case .object(let object) = payload else { return [] }
        return Set(object.keys)
    }

    @Test func createQueuesPostBody() throws {
        let row = try repository.create(name: "Pets", type: .expense, parentId: nil, icon: "\u{1F355}")

        #expect(row.id == "id-1")
        let changes = try store.changes()
        #expect(changes.count == 1)
        #expect(changes[0].changeKind == .create)
        let body = try changes[0].payloadValue()
        #expect(payloadKeys(body) == ["id", "name", "type", "icon", "clientModifiedAt"])
        #expect(body["name"] == .string("Pets"))
        #expect(body["type"] == .string("expense"))
        #expect(body["icon"] == .string("\u{1F355}"))
        #expect(row.icon == "\u{1F355}")
        #expect(try stored("id-1").parentId == nil)
        #expect(try stored("id-1").icon == "\u{1F355}")
    }

    @Test func updateIconQueuesIcon() throws {
        try Fixtures.seed(store, [Fixtures.category("c", name: "Food", icon: "\u{1F355}")])

        try repository.update("c", .init(icon: "\u{1F35C}"))

        #expect(try stored("c").icon == "\u{1F35C}")
        let body = try #require(try store.changes().first).payloadValue()
        #expect(payloadKeys(body) == ["icon", "clientModifiedAt"])
        #expect(body["icon"] == .string("\u{1F35C}"))
    }

    @Test func unchangedIconQueuesNothing() throws {
        try Fixtures.seed(store, [Fixtures.category("c", name: "Food", icon: "\u{1F355}")])

        try repository.update("c", .init(icon: "\u{1F355}"))

        #expect(try store.changes().isEmpty)
    }

    @Test func createWithParentSendsParentId() throws {
        try repository.create(name: "Dog food", type: .expense, parentId: "p", icon: "\u{1F355}")

        let body = try #require(try store.changes().first).payloadValue()
        #expect(body["parentId"] == .string("p"))
    }

    @Test func updateSendsOnlyChangedFields() throws {
        try Fixtures.seed(store, [Fixtures.category("c", name: "Food")])

        try repository.update("c", .init(name: "Groceries", type: .expense))

        #expect(try stored("c").name == "Groceries")
        let body = try #require(try store.changes().first).payloadValue()
        #expect(payloadKeys(body) == ["name", "clientModifiedAt"])
    }

    @Test func updateWithoutChangesQueuesNothing() throws {
        try Fixtures.seed(store, [Fixtures.category("c", name: "Food")])

        try repository.update("c", .init(name: "Food"))

        #expect(try store.changes().isEmpty)
    }

    @Test func clearParentSendsEmptyString() throws {
        try Fixtures.seed(store, [Fixtures.category("c", parentId: "p")])

        try repository.update("c", .init(parentId: ""))

        #expect(try stored("c").parentId == nil)
        let body = try #require(try store.changes().first).payloadValue()
        #expect(payloadKeys(body) == ["parentId", "clientModifiedAt"])
        #expect(body["parentId"] == .string(""))
    }

    @Test func clearParentOnUnsentCreateSendsNull() throws {
        try repository.create(name: "Dog food", type: .expense, parentId: "p", icon: "\u{1F355}")

        try repository.update("id-1", .init(parentId: ""))

        #expect(try stored("id-1").parentId == nil)
        let changes = try store.changes()
        #expect(changes.count == 1)
        #expect(try changes[0].payloadValue()["parentId"] == .null)
    }

    @Test func editMergesIntoUnsentCreate() throws {
        try repository.create(name: "Pets", type: .expense, parentId: nil, icon: "\u{1F355}")

        try repository.update("id-1", .init(name: "Animals", parentId: "p"))

        let changes = try store.changes()
        #expect(changes.count == 1)
        #expect(changes[0].changeKind == .create)
        let body = try changes[0].payloadValue()
        #expect(body["name"] == .string("Animals"))
        #expect(body["parentId"] == .string("p"))
    }

    @Test func updateMissingThrowsNotFound() throws {
        #expect(throws: CategoryRepository.RepositoryError.notFound) {
            try repository.update("missing", .init(name: "x"))
        }
    }

    @Test func deleteQueuesDelete() throws {
        try Fixtures.seed(store, [Fixtures.category("c")])

        try repository.delete("c")

        let changes = try store.changes()
        #expect(changes.count == 1)
        #expect(changes[0].changeKind == .delete)
        #expect(changes[0].rowId == "c")
    }
}
