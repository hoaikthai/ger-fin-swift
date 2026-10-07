import Foundation

enum CategoryIcon {
    static let fallback = "creditcard.fill"

    // Order matters: the first rule whose keyword appears in the name wins.
    // Health precedes transport so "Healthcare" is not captured by the "car" keyword.
    private static let rules: [(keywords: [String], symbol: String)] = [
        (["salary", "wage", "bonus", "work"], "briefcase.fill"),
        (["freelance"], "laptopcomputer"),
        (["coffee", "cafe"], "cup.and.saucer.fill"),
        (["food", "dining", "grocer", "restaurant"], "cart.fill"),
        (["electric", "utilit", "water", "internet", "bill"], "bolt.fill"),
        (["rent", "home", "house"], "house.fill"),
        (["health", "medical", "pharma"], "cross.case.fill"),
        (["transport", "fuel", "taxi", "car"], "car.fill"),
        (["shop", "cloth"], "bag.fill"),
        (["entertain", "movie", "game"], "film.fill"),
    ]

    static func symbol(for categoryName: String?) -> String {
        guard let name = categoryName?.lowercased(), !name.isEmpty else { return fallback }
        return rules.first { rule in rule.keywords.contains { name.contains($0) } }?.symbol ?? fallback
    }
}
