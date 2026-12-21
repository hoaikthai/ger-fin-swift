import Foundation
import Testing
@testable import GerFin

@MainActor
struct SettingsRepositoryTests {
    let store: LocalStore
    let repository: SettingsRepository

    init() throws {
        store = try Fixtures.store()
        repository = SettingsRepository(store: store, writer: ChangeWriter(store: store))
    }

    private func hidden() throws -> [String] {
        try #require(try store.record(.userSettings, id: "settings-1")).decoded(UserSettingsDTO.self).hiddenCategoryIds
    }

    @Test func hideAppendsId() throws {
        try Fixtures.seed(store, [Fixtures.settings()])

        try repository.setCategoryHidden("c1", hidden: true)

        #expect(try hidden() == ["c1"])
        let body = try #require(try store.changes().first).payloadValue()
        #expect(body["hiddenCategoryIds"] == .array([.string("c1")]))
        guard case .object(let object) = body else { Issue.record("not an object"); return }
        #expect(Set(object.keys) == ["hiddenCategoryIds", "clientModifiedAt"])
    }

    @Test func unhideRemovesId() throws {
        try Fixtures.seed(store, [Fixtures.settings(hiddenCategoryIds: ["c1", "c2"])])

        try repository.setCategoryHidden("c1", hidden: false)

        #expect(try hidden() == ["c2"])
        let body = try #require(try store.changes().first).payloadValue()
        #expect(body["hiddenCategoryIds"] == .array([.string("c2")]))
    }

    @Test func hideTwiceKeepsOneEntry() throws {
        try Fixtures.seed(store, [Fixtures.settings()])

        try repository.setCategoryHidden("c1", hidden: true)
        try repository.setCategoryHidden("c1", hidden: true)

        #expect(try hidden() == ["c1"])
        #expect(try store.changes().count == 1)
    }

    @Test func unhideWhenVisibleWritesNothing() throws {
        try Fixtures.seed(store, [Fixtures.settings()])

        try repository.setCategoryHidden("c1", hidden: false)

        #expect(try store.changes().isEmpty)
    }

    @Test func hideMergesIntoUnsentSettingsChange() throws {
        try Fixtures.seed(store, [Fixtures.settings()])

        try repository.setCategoryHidden("c1", hidden: true)
        try repository.setCategoryHidden("c2", hidden: true)

        let changes = try store.changes()
        #expect(changes.count == 1)
        #expect(try changes[0].payloadValue()["hiddenCategoryIds"] == .array([.string("c1"), .string("c2")]))
    }

    @Test func noSettingsThrowsUnavailable() throws {
        #expect(throws: SettingsRepository.RepositoryError.settingsUnavailable) {
            try repository.setCategoryHidden("c1", hidden: true)
        }
    }

    @Test func createThenHideQueuesCreateFirst() throws {
        try Fixtures.seed(store, [Fixtures.settings()])
        let categories = CategoryRepository(store: store, writer: ChangeWriter(store: store))
        let created = try categories.create(name: "Pets", type: .expense, parentId: nil)

        try repository.setCategoryHidden(created.id, hidden: true)

        let changes = try store.changes()
        #expect(changes.count == 2)
        let create = try #require(changes.first { $0.changeTarget.entity == .category })
        let settings = try #require(changes.first { $0.changeTarget.entity == .userSettings })
        #expect(create.seq < settings.seq)
    }

    @Test func hideAfterCreateMovesMergedSettingsChangeAfterCreate() throws {
        try Fixtures.seed(store, [Fixtures.settings()])
        let categories = CategoryRepository(store: store, writer: ChangeWriter(store: store))
        try repository.setCategoryHidden("d1", hidden: true)
        let created = try categories.create(name: "Pets", type: .expense, parentId: nil)

        try repository.setCategoryHidden(created.id, hidden: true)

        let changes = try store.changes()
        let settings = changes.filter { $0.changeTarget.entity == .userSettings }
        #expect(settings.count == 1)
        let create = try #require(changes.first { $0.changeTarget.entity == .category })
        let merged = try #require(settings.first)
        #expect(create.seq < merged.seq)
        #expect(try merged.payloadValue()["hiddenCategoryIds"] == .array([.string("d1"), .string(created.id)]))
    }
}
