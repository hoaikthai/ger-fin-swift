import Foundation
import SwiftData

enum LocalStoreSchemaV1: VersionedSchema {
    static let versionIdentifier = Schema.Version(1, 0, 0)
    static var models: [any PersistentModel.Type] { [EntityRecord.self, PendingChange.self, SyncState.self] }

    @Model
    final class EntityRecord {
        #Unique<EntityRecord>([\.table, \.rowId])
        #Index<EntityRecord>([\.table], [\.table, \.date])

        var table: String
        var rowId: String
        var json: Data
        var serverJSON: Data?
        var date: Date
        var deletedLocally: Bool
        var balancePending: Bool
        var balanceBase: Data?
        var confirmedAt: Date?

        init(table: String, rowId: String, json: Data) {
            self.table = table
            self.rowId = rowId
            self.json = json
            serverJSON = json
            date = .distantPast
            deletedLocally = false
            balancePending = false
            balanceBase = nil
            confirmedAt = nil
        }
    }

    @Model
    final class PendingChange {
        var seq: Int64
        var target: String
        var rowId: String
        var kind: String
        var payload: Data
        var attempts: Int
        var lastError: String?
        var status: String
        var createdAt: Date

        init(seq: Int64, target: String, rowId: String, kind: String, payload: Data) {
            self.seq = seq
            self.target = target
            self.rowId = rowId
            self.kind = kind
            self.payload = payload
            attempts = 0
            lastError = nil
            status = "queued"
            createdAt = .now
        }
    }

    @Model
    final class SyncState {
        var cursor: Int64
        var lastSyncedAt: Date?
        var ownerUserId: String?
        var ratesJSON: Data?
        var nextChangeSeq: Int64

        init() {
            cursor = 0
            lastSyncedAt = nil
            ownerUserId = nil
            ratesJSON = nil
            nextChangeSeq = 1
        }
    }
}

enum LocalStoreSchemaV2: VersionedSchema {
    static let versionIdentifier = Schema.Version(2, 0, 0)
    static var models: [any PersistentModel.Type] { [EntityRecord.self, PendingChange.self, SyncState.self] }
}

enum LocalStoreMigrationPlan: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] { [LocalStoreSchemaV1.self, LocalStoreSchemaV2.self] }
    static var stages: [MigrationStage] {
        [.lightweight(fromVersion: LocalStoreSchemaV1.self, toVersion: LocalStoreSchemaV2.self)]
    }
}
