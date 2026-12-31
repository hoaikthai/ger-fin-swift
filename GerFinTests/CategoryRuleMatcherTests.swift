import Foundation
import Testing

@testable import GerFin

struct CategoryRuleMatcherTests {
    private let expense = CategoryDTO(id: "c-1", name: "Food", type: "expense")
    private let income = CategoryDTO(id: "c-2", name: "Salary", type: "income")
    private let other = CategoryDTO(id: "c-3", name: "Taxi", type: "expense")

    private func rule(_ id: String, _ keyword: String, _ categoryId: String, createdAt: Date? = nil) -> CategoryRuleDTO {
        CategoryRuleDTO(id: id, keyword: keyword, categoryId: categoryId, createdAt: createdAt)
    }

    private func match(
        _ text: String, type: TransactionType = .expense, rules: [CategoryRuleDTO], hidden: Set<String> = []
    ) -> CategoryRuleDTO? {
        CategoryRuleMatcher.match(
            text: text, type: type, rules: rules, categories: [expense, income, other], hiddenIds: hidden)
    }

    @Test func foldsVietnamese() {
        #expect(TextFolding.fold("PHỞ Đất") == "pho dat")
    }

    @Test func matchesContainedKeyword() {
        let result = match("GRAB*TRIP 123", rules: [rule("r-1", "GRAB", "c-1")])
        #expect(result?.id == "r-1")
    }

    @Test func longestKeywordWins() {
        let rules = [rule("r-1", "GRAB", "c-1"), rule("r-2", "GRAB FOOD", "c-3")]
        #expect(match("grab food hcm", rules: rules)?.id == "r-2")
    }

    @Test func tieGoesToNewestRule() {
        let older = rule("r-1", "GRAB", "c-1", createdAt: Date(timeIntervalSince1970: 100))
        let newer = rule("r-2", "GRAB", "c-3", createdAt: Date(timeIntervalSince1970: 200))
        #expect(match("grab", rules: [older, newer])?.id == "r-2")
        #expect(match("grab", rules: [newer, older])?.id == "r-2")
        let unsynced = rule("r-3", "GRAB", "c-3")
        #expect(match("grab", rules: [older, unsynced, newer])?.id == "r-3")
    }

    @Test func typeMustMatchCategory() {
        #expect(match("grab", type: .expense, rules: [rule("r-1", "GRAB", "c-2")]) == nil)
        #expect(match("grab", type: .income, rules: [rule("r-1", "GRAB", "c-2")])?.id == "r-1")
    }

    @Test func skipsDeletedOrHiddenCategory() {
        let rules = [rule("r-1", "GRAB FOOD", "c-3"), rule("r-2", "GRAB", "c-1")]
        #expect(match("grab food", rules: rules, hidden: ["c-3"])?.id == "r-2")
        let missing = [rule("r-1", "GRAB FOOD", "c-gone"), rule("r-2", "GRAB", "c-1")]
        #expect(match("grab food", rules: missing)?.id == "r-2")
        #expect(match("grab food", rules: [rule("r-1", "GRAB", "c-3")], hidden: ["c-3"]) == nil)
    }
}
