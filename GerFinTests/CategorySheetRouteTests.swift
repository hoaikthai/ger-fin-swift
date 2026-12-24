import Testing

@testable import GerFin

struct CategorySheetRouteTests {
    @Test func idsAreStable() {
        #expect(CategorySheetRoute.new(.expense).id == "new-expense")
        #expect(CategorySheetRoute.new(.income).id == "new-income")
        #expect(CategorySheetRoute.edit("cat-9").id == "cat-9")
    }
}
