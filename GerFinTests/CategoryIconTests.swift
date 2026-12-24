import Testing

@testable import GerFin

struct CategoryIconTests {
    @Test(arguments: [
        ("Salary", "briefcase.fill"),
        ("Freelance Project", "laptopcomputer"),
        ("Coffee Shop", "cup.and.saucer.fill"),
        ("Food & Dining", "cart.fill"),
        ("Utilities", "bolt.fill"),
        ("Transport", "car.fill"),
        ("Rent", "house.fill"),
        ("Healthcare", "cross.case.fill"),
        ("Shopping", "bag.fill"),
        ("Entertainment", "film.fill"),
    ])
    func matchesKeywords(name: String, symbol: String) {
        #expect(CategoryIcon.symbol(for: name) == symbol)
    }

    @Test func fallsBackForUnknownOrMissing() {
        #expect(CategoryIcon.symbol(for: "Misc") == CategoryIcon.fallback)
        #expect(CategoryIcon.symbol(for: nil) == CategoryIcon.fallback)
        #expect(CategoryIcon.symbol(for: "") == CategoryIcon.fallback)
    }
}
