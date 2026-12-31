import Foundation
import Testing

@testable import GerFin

@MainActor
struct CategoryRuleRepositoryTests {
    let store: LocalStore
    let repository: CategoryRuleRepository
    let fixedNow = Fixtures.date("2026-12-31T10:00:00Z")

    init() throws {
        store = try Fixtures.store()
        let writer = ChangeWriter(store: store)
        let stamp = Fixtures.date("2026-12-31T10:00:00Z")
        repository = CategoryRuleRepository(
            store: store, writer: writer, makeId: { "rule-new" }, now: { stamp })
    }

    private func stored(_ id: String) throws -> CategoryRuleDTO {
        try #require(try store.record(.categoryRule, id: id)).decoded(CategoryRuleDTO.self)
    }

    private func keys(_ payload: JSONValue) -> Set<String> {
        guard case .object(let object) = payload else { return [] }
        return Set(object.keys)
    }

    @Test func createTrimsKeywordAndQueuesBody() throws {
        let row = try repository.create(keyword: "  GRAB ", categoryId: "c1")

        #expect(row.id == "rule-new")
        let saved = try stored("rule-new")
        #expect(saved.keyword == "GRAB")
        #expect(saved.categoryId == "c1")
        #expect(saved.createdAt == fixedNow)
        let body = try #require(try store.changes().first).payloadValue()
        #expect(keys(body) == ["id", "keyword", "categoryId", "clientModifiedAt"])
        #expect(body["keyword"] == .string("GRAB"))
        #expect(body["categoryId"] == .string("c1"))
    }

    @Test func rejectsKeywordLength() throws {
        for keyword in ["", "  ", String(repeating: "a", count: 101)] {
            #expect(throws: CategoryRuleRepository.RepositoryError.keywordLength) {
                try repository.create(keyword: keyword, categoryId: "c1")
            }
        }
        #expect(try store.changes().isEmpty)
        #expect(try store.records(.categoryRule).isEmpty)
    }

    @Test func countsKeywordLengthInUnicodeScalars() throws {
        let keyword = String(repeating: "e\u{0301}", count: 60)
        #expect(keyword.count == 60)

        #expect(throws: CategoryRuleRepository.RepositoryError.keywordLength) {
            try repository.create(keyword: keyword, categoryId: "c1")
        }
        #expect(try store.changes().isEmpty)
    }

    @Test func acceptsKeywordOfExactlyOneHundredCharacters() throws {
        try repository.create(keyword: String(repeating: "a", count: 100), categoryId: "c1")

        #expect(try store.changes().count == 1)
    }

    @Test func updateSendsOnlyChangedFields() throws {
        try Fixtures.seed(store, [Fixtures.categoryRule("r1", keyword: "GRAB", categoryId: "c1")])

        try repository.update("r1", keyword: " BE ", categoryId: nil)

        let saved = try stored("r1")
        #expect(saved.keyword == "BE")
        #expect(saved.categoryId == "c1")
        let body = try #require(try store.changes().first).payloadValue()
        #expect(keys(body) == ["keyword", "clientModifiedAt"])
    }

    @Test func updateCategoryOnly() throws {
        try Fixtures.seed(store, [Fixtures.categoryRule("r1")])

        try repository.update("r1", keyword: nil, categoryId: "c2")

        #expect(try stored("r1").categoryId == "c2")
        let body = try #require(try store.changes().first).payloadValue()
        #expect(keys(body) == ["categoryId", "clientModifiedAt"])
    }

    @Test func updateRejectsKeywordLengthAndMissingRow() throws {
        try Fixtures.seed(store, [Fixtures.categoryRule("r1")])

        #expect(throws: CategoryRuleRepository.RepositoryError.keywordLength) {
            try repository.update("r1", keyword: "  ", categoryId: nil)
        }
        #expect(throws: CategoryRuleRepository.RepositoryError.notFound) {
            try repository.update("missing", keyword: "X", categoryId: nil)
        }
        #expect(try store.changes().isEmpty)
    }

    @Test func deleteQueuesDelete() throws {
        try Fixtures.seed(store, [Fixtures.categoryRule("r1")])

        try repository.delete("r1")

        let record = try #require(try store.record(.categoryRule, id: "r1"))
        #expect(record.deletedLocally)
        #expect(try store.changes().last?.changeKind == .delete)
    }

    @Test func deleteMissingThrowsNotFound() throws {
        #expect(throws: CategoryRuleRepository.RepositoryError.notFound) {
            try repository.delete("missing")
        }
    }
}
