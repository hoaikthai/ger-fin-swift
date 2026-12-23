import Foundation
import Observation

@MainActor
@Observable
final class RecurringListModel {
    private(set) var sections: [RecurringSection] = []
    private(set) var errorMessage: String?

    @ObservationIgnored private let reader: LocalReader
    @ObservationIgnored private let now: () -> Date

    init(reader: LocalReader, now: @escaping () -> Date = Date.init) {
        self.reader = reader
        self.now = now
    }

    var revision: Int { reader.revision }
    var isEmpty: Bool { sections.isEmpty }

    func load() {
        do {
            sections = try makeSections()
            errorMessage = nil
        } catch {
            errorMessage = String(localized: "errors.unexpected")
        }
    }

    func dismissError() {
        errorMessage = nil
    }

    private func makeSections() throws -> [RecurringSection] {
        let templates = try reader.all(RecurringTransactionDTO.self)
        let currencies = Dictionary(try reader.all(AccountDTO.self).map { ($0.id, $0.currency) },
                                    uniquingKeysWith: { first, _ in first })
        let statuses = try reader.rowStatuses()

        func row(_ template: RecurringTransactionDTO) -> RecurringRowItem {
            RecurringRowItem(id: template.id, description: template.description,
                             amount: template.type == .expense ? -abs(template.amount) : abs(template.amount),
                             currency: currencies[template.accountId] ?? DashboardViewModel.fallbackCurrency,
                             frequency: RecurrenceFrequency(rawValue: template.frequency),
                             status: Self.status(of: template), syncStatus: statuses[template.id])
        }

        let byDescription: (RecurringRowItem, RecurringRowItem) -> Bool = {
            $0.description.localizedStandardCompare($1.description) == .orderedAscending
        }
        let active = templates.filter(\.isActive).map(row).sorted {
            if case .next(let left) = $0.status, case .next(let right) = $1.status, left != right { return left < right }
            return byDescription($0, $1)
        }
        let ended = templates.filter { !$0.isActive }.map(row).sorted(by: byDescription)
        let all: [(RecurringSectionKind, [RecurringRowItem])] = [(.active, active), (.ended, ended)]
        return all.filter { !$0.1.isEmpty }.map { RecurringSection(kind: $0.0, rows: $0.1) }
    }

    private static func status(of template: RecurringTransactionDTO) -> RecurringStatus {
        if template.isActive { return .next(template.nextDueDate ?? template.startDate) }
        guard let endDate = template.endDate, let nextDue = template.nextDueDate,
              BudgetPeriod.utc.startOfDay(for: nextDue) > BudgetPeriod.utc.startOfDay(for: endDate) else {
            return .paused
        }
        return .ended(endDate)
    }
}
