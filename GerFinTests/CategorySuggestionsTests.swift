import Testing

@testable import GerFin

@MainActor
struct CategorySuggestionsTests {
    static let candidates: [CategoryDTO] = [
        Fixtures.category("food", name: "Food"),
        Fixtures.category("coffee", name: "Coffee", parentId: "food"),
        Fixtures.category("groceries", name: "Groceries", parentId: "food"),
        Fixtures.category("bills", name: "Bills"),
        Fixtures.category("fun", name: "Fun"),
        Fixtures.category("gifts", name: "Gifts"),
        Fixtures.category("health", name: "Health"),
        Fixtures.category("rent", name: "Rent"),
        Fixtures.category("taxi", name: "Taxi"),
    ]

    @Test func topOrdersUsedFirstThenParentsByName() {
        let top = CategorySuggestions.top(
            Self.candidates, usage: ["taxi": 5, "rent": 3, "fun": 1], selectedId: nil)

        #expect(top.map(\.id) == ["taxi", "rent", "fun", "bills", "food", "gifts", "health"])
    }

    @Test func topIncludesUsedChild() {
        let top = CategorySuggestions.top(Self.candidates, usage: ["coffee": 4], selectedId: nil)

        #expect(top.first?.id == "coffee")
        #expect(top.count == CategorySuggestions.limit)
    }

    @Test func topReplacesLastWithSelectedOutsideTop() {
        let top = CategorySuggestions.top(Self.candidates, usage: [:], selectedId: "taxi")

        #expect(top.count == CategorySuggestions.limit)
        #expect(top.last?.id == "taxi")
    }

    @Test func topKeepsSelectedAlreadyInTop() {
        let plain = CategorySuggestions.top(Self.candidates, usage: [:], selectedId: nil)
        let top = CategorySuggestions.top(Self.candidates, usage: [:], selectedId: plain[2].id)

        #expect(top == plain)
    }

    @Test func topIgnoresSelectedMissingFromCandidates() {
        let top = CategorySuggestions.top(Self.candidates, usage: [:], selectedId: "ghost")

        #expect(top.count == CategorySuggestions.limit)
        #expect(!top.contains { $0.id == "ghost" })
    }

    @Test func groupsSortParentsAndChildrenByName() {
        let groups = CategorySuggestions.groups(Self.candidates)

        #expect(groups.map(\.parent.name) == ["Bills", "Food", "Fun", "Gifts", "Health", "Rent", "Taxi"])
        #expect(groups.first { $0.id == "food" }?.children.map(\.name) == ["Coffee", "Groceries"])
    }

    @Test func orphanChildBecomesOwnGroup() {
        let groups = CategorySuggestions.groups([Fixtures.category("coffee", name: "Coffee", parentId: "gone")])

        #expect(groups.map(\.id) == ["coffee"])
        #expect(groups.first?.children.isEmpty == true)
    }

    @Test func filterKeepsOnlyMatchingChildren() {
        let result = CategorySuggestions.filter(CategorySuggestions.groups(Self.candidates), query: "cof")

        #expect(result.map(\.id) == ["food"])
        #expect(result.first?.children.map(\.name) == ["Coffee"])
    }

    @Test func filterKeepsAllChildrenWhenParentMatches() {
        let result = CategorySuggestions.filter(CategorySuggestions.groups(Self.candidates), query: "food")

        #expect(result.map(\.id) == ["food"])
        #expect(result.first?.children.count == 2)
    }

    @Test func filterIgnoresCaseAndDiacritics() {
        let groups = CategorySuggestions.groups([Fixtures.category("cafe", name: "Café")])

        #expect(CategorySuggestions.filter(groups, query: "CAFE").count == 1)
    }

    @Test func blankQueryReturnsEverything() {
        let groups = CategorySuggestions.groups(Self.candidates)

        #expect(CategorySuggestions.filter(groups, query: "") == groups)
        #expect(CategorySuggestions.filter(groups, query: "  ") == groups)
    }
}
