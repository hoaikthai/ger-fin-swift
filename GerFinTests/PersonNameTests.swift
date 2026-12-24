import Testing

@testable import GerFin

struct PersonNameTests {
    @Test func singleWordHasNoLastName() {
        #expect(PersonName(fullName: "Hoai") == PersonName(firstName: "Hoai", lastName: nil))
    }

    @Test func splitsOnFirstSpace() {
        #expect(PersonName(fullName: "Nguyen Van A") == PersonName(firstName: "Nguyen", lastName: "Van A"))
    }

    @Test func trimsOuterAndGapWhitespace() {
        #expect(PersonName(fullName: "  Nguyen   Van  A  ") == PersonName(firstName: "Nguyen", lastName: "Van  A"))
    }
}
