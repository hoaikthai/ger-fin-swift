import Foundation
import Observation

@MainActor
@Observable
final class DebtHistoryModel {
    private(set) var entries: [DebtEntryDTO] = []
    private(set) var personName = ""
    private(set) var errorMessage: String?

    let personId: String
    @ObservationIgnored private let reader: LocalReader
    @ObservationIgnored private let repository: DebtRepository

    init(personId: String, reader: LocalReader, repository: DebtRepository) {
        self.personId = personId
        self.reader = reader
        self.repository = repository
    }

    var revision: Int { reader.revision }

    func load() {
        do {
            personName = try reader.people().first { $0.id == personId }?.name ?? ""
            entries = try reader.debtEntries(personId: personId)
            errorMessage = nil
        } catch {
            errorMessage = String(localized: "errors.unexpected")
        }
    }

    func kindLabel(_ kind: DebtKind) -> String {
        switch kind {
        case .lent: String(localized: "debts.kind.lent")
        case .borrowed: String(localized: "debts.kind.borrowed")
        case .collected: String(localized: "debts.kind.collected")
        case .repaid: String(localized: "debts.kind.repaid")
        }
    }

    func title(for entry: DebtEntryDTO) -> String {
        entry.description.isEmpty
            ? DebtRepository.defaultDescription(kind: entry.kind, personName: personName) : entry.description
    }

    func delete(_ id: String) -> Bool {
        do {
            try repository.delete(entryId: id)
            errorMessage = nil
            return true
        } catch {
            errorMessage = TransactionFormModel.message(for: error)
            return false
        }
    }

    func dismissError() {
        errorMessage = nil
    }
}
