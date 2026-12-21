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

    func setBaseCurrency(_ code: String) throws {
        var row = try settingsRow()
        guard row.baseCurrency != code else { return }
        row.baseCurrency = code
        try writer.update(row, changes: .object(["baseCurrency": .string(code)]), requeuesAtEnd: true)
    }

    func setDefaultAccount(_ accountId: String?) throws {
        var row = try settingsRow()
        guard row.defaultAccountId != accountId else { return }
        row.defaultAccountId = accountId
        try writer.update(row, changes: .object(["defaultAccountId": .string(accountId ?? "")]),
                          requeuesAtEnd: true)
    }

    func setFirstWeekday(_ day: Int) throws {
        var row = try settingsRow()
        guard row.firstWeekday != day else { return }
        row.firstWeekday = day
        try writer.update(row, changes: .object(["firstWeekday": .number(Double(day))]), requeuesAtEnd: true)
    }

    private func settingsRow() throws -> UserSettingsDTO {
        guard let record = try store.records(.userSettings).first else {
            throw RepositoryError.settingsUnavailable
        }
        return try record.decoded(UserSettingsDTO.self)
    }
}
