import Foundation

struct DebtBalance: Identifiable, Equatable {
    let person: PersonDTO
    let currency: String
    let amount: Decimal

    var id: String { "\(person.id)-\(currency)" }
}

enum DebtBalances {
    static func compute(people: [PersonDTO], entries: [DebtEntryDTO]) -> [DebtBalance] {
        let peopleById = Dictionary(people.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        var totals: [String: [String: Decimal]] = [:]
        for entry in entries where peopleById[entry.personId] != nil {
            totals[entry.personId, default: [:]][entry.currency, default: 0] += signed(entry)
        }
        return totals.flatMap { personId, byCurrency in
            byCurrency.map { DebtBalance(person: peopleById[personId]!, currency: $0.key, amount: $0.value) }
        }
        .sorted { lhs, rhs in
            let (left, right) = (abs(lhs.amount), abs(rhs.amount))
            if left != right { return left > right }
            if lhs.person.name != rhs.person.name { return lhs.person.name < rhs.person.name }
            return lhs.currency < rhs.currency
        }
    }

    static func open(
        personId: String, currency: String, entries: [DebtEntryDTO], excluding entryId: String? = nil
    ) -> Decimal {
        entries
            .filter { $0.personId == personId && $0.currency == currency && $0.id != entryId }
            .reduce(0) { $0 + signed($1) }
    }

    private static func signed(_ entry: DebtEntryDTO) -> Decimal {
        Decimal(entry.kind.sign) * entry.amount
    }
}
