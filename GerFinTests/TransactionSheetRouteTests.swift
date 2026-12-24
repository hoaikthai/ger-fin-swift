import Testing

@testable import GerFin

struct TransactionSheetRouteTests {
    @Test func routeIdsAreStable() {
        #expect(TransactionSheetRoute.new(.transfer).id == "new-transfer")
        #expect(TransactionSheetRoute.edit("t1").id == "edit-t1")
    }
}
