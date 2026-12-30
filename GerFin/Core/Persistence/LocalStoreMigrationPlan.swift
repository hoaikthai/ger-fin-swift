import Foundation
import SwiftData

enum LocalStoreMigrationPlan: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] {
        [LocalStoreSchemaV1.self, LocalStoreSchemaV2.self, LocalStoreSchemaV3.self]
    }

    static var stages: [MigrationStage] {
        [
            .lightweight(fromVersion: LocalStoreSchemaV1.self, toVersion: LocalStoreSchemaV2.self),
            .lightweight(fromVersion: LocalStoreSchemaV2.self, toVersion: LocalStoreSchemaV3.self),
        ]
    }
}
