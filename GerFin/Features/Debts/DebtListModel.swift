import Foundation
import Observation

@MainActor
@Observable
final class DebtListModel {
    private(set) var owedToYou: [DebtBalance] = []
    private(set) var youOwe: [DebtBalance] = []
    private(set) var settled: [DebtBalance] = []
    private(set) var errorMessage: String?
    var showsSettled = false

    @ObservationIgnored private let reader: LocalReader

    init(reader: LocalReader) {
        self.reader = reader
    }

    var revision: Int { reader.revision }
    var isEmpty: Bool { owedToYou.isEmpty && youOwe.isEmpty && settled.isEmpty }
    var visibleSettled: [DebtBalance] { showsSettled ? settled : [] }

    func load() {
        do {
            let balances = DebtBalances.compute(people: try reader.people(), entries: try reader.debtEntries())
            owedToYou = balances.filter { $0.amount > 0 }
            youOwe = balances.filter { $0.amount < 0 }
            settled = balances.filter { $0.amount == 0 }
            errorMessage = nil
        } catch {
            errorMessage = String(localized: "errors.unexpected")
        }
    }
}
