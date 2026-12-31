import Foundation
import Testing

@testable import GerFin

@MainActor
struct ShortcutServicesTests {
    private let request = ShortcutRequest(
        source: .applePay(amountText: "120.000 ₫", merchant: nil), accountId: "no-such-account", categoryId: nil)

    private func environment() -> AppEnvironment {
        AppEnvironment.make(
            arguments: [AppEnvironment.stubLaunchArgument, AppEnvironment.signedInLaunchArgument], info: [:])
    }

    @Test func storedTokenCountsAsSignedIn() {
        let environment = environment()
        environment.session.needsSignIn = true
        let services = ShortcutServices(environment: environment)

        #expect(throws: ShortcutError.accountUnavailable) { try services.service.add(request) }
    }

    @Test func loggedOutSessionIsSignedOut() {
        let environment = environment()
        let services = ShortcutServices(environment: environment)
        environment.session.logout()

        #expect(throws: ShortcutError.signedOut) { try services.service.add(request) }
    }
}
