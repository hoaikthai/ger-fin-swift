import Foundation
import SwiftData

enum LocalStoreSchemaV3: VersionedSchema {
    static let versionIdentifier = Schema.Version(3, 0, 0)
    static var models: [any PersistentModel.Type] { [EntityRecord.self, PendingChange.self, SyncState.self] }
}
