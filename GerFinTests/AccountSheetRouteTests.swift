import Testing

@testable import GerFin

struct AccountSheetRouteTests {
    @Test func routeIdsAreStable() {
        #expect(AccountSheetRoute.new.id == "new")
        #expect(AccountSheetRoute.edit("a1").id == "a1")
    }
}
