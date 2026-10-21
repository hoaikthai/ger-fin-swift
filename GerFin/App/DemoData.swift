import Foundation

/// Fills a store with the stub feed, for `-uiTestSignedIn` launches and previews.
enum DemoData {
    static let userId = "demo-user"

    @MainActor
    static func seed(_ store: LocalStore, now: Date) throws {
        let page = try JSONCoding.makeDecoder().decode(SyncChanges.self, from: Data(StubAPIClient.demoSyncJSON.utf8))
        for (entity, row) in try page.storedRows() {
            store.context.insert(EntityRecord(table: entity, stored: row, confirmed: true))
        }
        let state = try store.state()
        state.cursor = page.cursor
        state.lastSyncedAt = now
        state.ownerUserId = userId
        try store.save()
    }
}
