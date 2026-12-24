import Foundation
import Testing

@testable import GerFin

@MainActor
struct FailedChangesModelTests {
    let store: LocalStore
    let writer: ChangeWriter
    let model: FailedChangesModel

    init() throws {
        store = try Fixtures.store()
        writer = ChangeWriter(store: store)
        model = FailedChangesModel(reader: LocalReader(store: store), writer: writer)
    }

    private func failedCreate(_ id: String, description: String) throws {
        try writer.create(Fixtures.transaction(id, description: description), body: .object([:]))
        let change = try #require(try store.changes(forRow: id).first)
        change.changeStatus = .failed
        change.lastError = "Category not found"
        change.lastStatus = 422
        try store.save()
    }

    @Test func listsFailedChanges() throws {
        try failedCreate("t1", description: "Coffee")
        model.reload()
        #expect(model.changes.map(\.title) == ["Coffee"])
        #expect(model.changes.first?.message == "The server rejected this request")
        #expect(model.changes.first?.detail == "Category not found")
    }

    @Test func retryRequeuesAndRemovesFromList() throws {
        try failedCreate("t1", description: "Coffee")
        model.reload()

        model.retry(try #require(model.changes.first))

        #expect(model.changes.isEmpty)
        #expect(try store.changes().first?.changeStatus == .queued)
    }

    @Test func discardDropsTheChangeAndTheNeverSyncedRow() throws {
        try failedCreate("t1", description: "Coffee")
        model.reload()

        model.discard(try #require(model.changes.first))

        #expect(model.changes.isEmpty)
        #expect(try store.record(.transaction, id: "t1") == nil)
    }
}
