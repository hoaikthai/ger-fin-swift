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

        #expect(top.map(\.id) == ["taxi", "rent", "fun"])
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
        let groups = CategorySuggestions.groups(Self.candidates, usage: [:])

        #expect(groups.map(\.parent.name) == ["Bills", "Food", "Fun", "Gifts", "Health", "Rent", "Taxi"])
        #expect(groups.first { $0.id == "food" }?.children.map(\.name) == ["Coffee", "Groceries"])
    }

    @Test func topReturnsThreeMostUsed() {
        let usage = ["taxi": 9, "rent": 7, "fun": 5, "gifts": 3, "health": 1]
        let top = CategorySuggestions.top(Self.candidates, usage: usage, selectedId: nil)

        #expect(CategorySuggestions.limit == 3)
        #expect(top.map(\.id) == ["taxi", "rent", "fun"])
    }

    @Test func groupsOrderParentsByOwnAndChildUses() {
        let candidates = [
            Fixtures.category("a", name: "Alpha"),
            Fixtures.category("a1", name: "Zed", parentId: "a"),
            Fixtures.category("a2", name: "Amy", parentId: "a"),
            Fixtures.category("a3", name: "Bob", parentId: "a"),
            Fixtures.category("b", name: "Beta"),
            Fixtures.category("c", name: "Aaa"),
        ]
        let groups = CategorySuggestions.groups(candidates, usage: ["a1": 5, "a3": 5, "b": 3])

        #expect(groups.map(\.id) == ["a", "b", "c"])
        #expect(groups.first?.children.map(\.id) == ["a3", "a1", "a2"])
    }

    @Test func groupsBreakTiesByName() {
        let candidates = [
            Fixtures.category("x", name: "Xylo"),
            Fixtures.category("m", name: "Mango"),
            Fixtures.category("u", name: "Used"),
            Fixtures.category("b", name: "Bread"),
        ]
        let groups = CategorySuggestions.groups(candidates, usage: ["x": 2, "m": 2, "u": 4])

        #expect(groups.map(\.id) == ["u", "m", "x", "b"])
    }

    @Test func groupOptionsCarryUses() {
        let candidates = [
            Fixtures.category("food", name: "Food"),
            Fixtures.category("coffee", name: "Coffee", parentId: "food"),
            Fixtures.category("tea", name: "Tea", parentId: "food"),
        ]
        let group = CategorySuggestions.groups(candidates, usage: ["food": 1, "coffee": 4])[0]

        #expect(group.parent.uses == 5)
        #expect(group.children.map(\.uses) == [4, 0])
    }

    @Test func orphanChildBecomesOwnGroup() {
        let groups = CategorySuggestions.groups(
            [Fixtures.category("coffee", name: "Coffee", parentId: "gone")], usage: [:])

        #expect(groups.map(\.id) == ["coffee"])
        #expect(groups.first?.children.isEmpty == true)
    }

    @Test func filterKeepsOnlyMatchingChildren() {
        let result = CategorySuggestions.filter(CategorySuggestions.groups(Self.candidates, usage: [:]), query: "cof")

        #expect(result.map(\.id) == ["food"])
        #expect(result.first?.children.map(\.name) == ["Coffee"])
    }

    @Test func filterKeepsAllChildrenWhenParentMatches() {
        let result = CategorySuggestions.filter(CategorySuggestions.groups(Self.candidates, usage: [:]), query: "food")

        #expect(result.map(\.id) == ["food"])
        #expect(result.first?.children.count == 2)
    }

    @Test func filterIgnoresCaseAndDiacritics() {
        let groups = CategorySuggestions.groups([Fixtures.category("cafe", name: "Café")], usage: [:])

        #expect(CategorySuggestions.filter(groups, query: "CAFE").count == 1)
    }

    @Test func blankQueryReturnsEverything() {
        let groups = CategorySuggestions.groups(Self.candidates, usage: [:])

        #expect(CategorySuggestions.filter(groups, query: "") == groups)
        #expect(CategorySuggestions.filter(groups, query: "  ") == groups)
    }
}
