import Foundation

struct ImportListItem: Identifiable, Sendable {
    let id: String
    let date: String
    let title: String
    let subtitle: String
    let amount: Decimal
    let currency: String
}

struct ImportListIndex: Sendable {
    typealias Section = (month: String, items: [ImportListItem])

    private struct Entry: Sendable {
        let item: ImportListItem
        let month: String
        let searchText: String
    }

    private let entries: [Entry]

    init(items: [ImportListItem]) {
        entries =
            items
            .sorted { ($0.date, $0.id) < ($1.date, $1.id) }
            .map { item in
                let text = [
                    item.title, item.subtitle, Formatters.currency(item.amount, code: item.currency), "\(item.amount)",
                ].joined(separator: "\n")
                return Entry(item: item, month: Self.monthKey(item.date), searchText: Self.fold(text))
            }
    }

    func sections(search: String, only ids: Set<String>?) -> [Section] {
        let query = Self.fold(search.trimmingCharacters(in: .whitespacesAndNewlines))
        var grouped: [String: [ImportListItem]] = [:]
        for entry in entries {
            if let ids, !ids.contains(entry.item.id) { continue }
            if !query.isEmpty, !entry.searchText.contains(query) { continue }
            grouped[entry.month, default: []].append(entry.item)
        }
        return grouped.keys
            .sorted { lhs, rhs in
                if lhs.isEmpty != rhs.isEmpty { return rhs.isEmpty }
                return lhs > rhs
            }
            .map { (month: $0, items: grouped[$0] ?? []) }
    }

    static func fold(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
            .replacingOccurrences(of: "đ", with: "d")
    }

    private static func monthKey(_ date: String) -> String {
        let bytes = Array(date.utf8)
        guard bytes.count >= 7, bytes[4] == UInt8(ascii: "-") else { return "" }
        let key = String(decoding: bytes[0..<7], as: UTF8.self)
        let digits = key.filter(\.isASCII).filter(\.isNumber)
        return digits.count == 6 ? key : ""
    }
}

extension ImportPreview {
    func duplicateItems() -> [ImportListItem] {
        duplicates.map { ImportListItem(row: $0.row) }
    }

    func unpairedItems() -> [ImportListItem] {
        transfers.unpairedLegs.map { ImportListItem(row: $0.row) }
    }

    func invalidItems() -> [ImportListItem] {
        invalidRows.map {
            ImportListItem(id: $0.sourceId, date: "", title: $0.sourceId, subtitle: "", amount: 0, currency: "")
        }
    }
}

extension ImportListItem {
    fileprivate init(row: RowSummary) {
        let note = row.note.trimmingCharacters(in: .whitespacesAndNewlines)
        let hasNote = !note.isEmpty
        self.init(
            id: row.sourceId, date: row.date, title: hasNote ? row.note : row.category,
            subtitle: hasNote ? row.category : row.wallet, amount: row.amount, currency: row.currency)
    }
}
