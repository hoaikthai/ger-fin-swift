import Foundation

enum ShortcutDialog {
    static func text(for outcome: ShortcutOutcome, currency: String) -> LocalizedStringResource {
        switch outcome {
        case .added(let row, let categoryName, nil):
            let amount = Formatters.currency(row.amount, code: currency)
            return "shortcuts.result.added \(amount) \(categoryName)"
        case .added(let row, let categoryName, let original?):
            let amount = Formatters.currency(row.amount, code: currency)
            let source = Formatters.currency(original.amount, code: original.currency)
            return "shortcuts.result.addedConverted \(amount) \(source) \(categoryName)"
        case .alreadyAdded(let row):
            let amount = Formatters.currency(row.amount, code: currency)
            return "shortcuts.result.alreadyAdded \(amount)"
        }
    }
}
