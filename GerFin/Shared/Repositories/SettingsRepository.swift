import Foundation

@MainActor
final class SettingsRepository {
    enum RepositoryError: Error, Equatable {
        case settingsUnavailable
    }

    private let store: LocalStore
    private let writer: ChangeWriter

    init(store: LocalStore, writer: ChangeWriter) {
        self.store = store
        self.writer = writer
    }

    func setCategoryHidden(_ categoryId: String, hidden: Bool) throws {
        guard let record = try store.records(.userSettings).first else {
            throw RepositoryError.settingsUnavailable
        }
        var row = try record.decoded(UserSettingsDTO.self)
        var ids = row.hiddenCategoryIds
        if hidden {
            guard !ids.contains(categoryId) else { return }
            ids.append(categoryId)
        } else {
            guard ids.contains(categoryId) else { return }
            ids.removeAll { $0 == categoryId }
        }
        row.hiddenCategoryIds = ids
        try writer.update(row, changes: .object(["hiddenCategoryIds": .array(ids.map { .string($0) })]),
                          requeuesAtEnd: true)
    }
}
