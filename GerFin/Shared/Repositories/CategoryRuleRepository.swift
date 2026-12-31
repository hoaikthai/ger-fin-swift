import Foundation

@MainActor
final class CategoryRuleRepository {
    enum RepositoryError: Error, Equatable {
        case keywordLength
        case notFound
    }

    private static let keywordLimit = 100

    private let store: LocalStore
    private let writer: ChangeWriter
    private let makeId: () -> String
    private let now: () -> Date

    init(
        store: LocalStore, writer: ChangeWriter,
        makeId: @escaping () -> String = TransactionRepository.newId,
        now: @escaping () -> Date = Date.init
    ) {
        self.store = store
        self.writer = writer
        self.makeId = makeId
        self.now = now
    }

    @discardableResult
    func create(keyword: String, categoryId: String) throws -> CategoryRuleDTO {
        let trimmed = try Self.validated(keyword)
        let row = CategoryRuleDTO(id: makeId(), keyword: trimmed, categoryId: categoryId, createdAt: now())
        try writer.create(row, body: .object(["keyword": .string(trimmed), "categoryId": .string(categoryId)]))
        return row
    }

    func update(_ id: String, keyword: String?, categoryId: String?) throws {
        var row = try liveRow(id)
        var changes: [String: JSONValue] = [:]
        if let keyword {
            let trimmed = try Self.validated(keyword)
            row.keyword = trimmed
            changes["keyword"] = .string(trimmed)
        }
        if let categoryId {
            row.categoryId = categoryId
            changes["categoryId"] = .string(categoryId)
        }
        if !changes.isEmpty { try writer.update(row, changes: .object(changes)) }
    }

    func delete(_ id: String) throws {
        _ = try liveRow(id)
        try writer.delete(.categoryRule, id: id)
    }

    private static func validated(_ keyword: String) throws -> String {
        let trimmed = keyword.trimmingCharacters(in: .whitespacesAndNewlines)
        guard (1...keywordLimit).contains(trimmed.unicodeScalars.count) else { throw RepositoryError.keywordLength }
        return trimmed
    }

    private func liveRow(_ id: String) throws -> CategoryRuleDTO {
        guard let record = try store.record(.categoryRule, id: id), !record.deletedLocally else {
            throw RepositoryError.notFound
        }
        return try record.decoded(CategoryRuleDTO.self)
    }
}

extension CategoryRuleRepository.RepositoryError: LocalizedError {
    var errorDescription: String? {
        switch self {
        case .keywordLength: String(localized: "rules.error.keywordLength")
        case .notFound: String(localized: "rules.error.notFound")
        }
    }
}
