import Foundation
import Testing
@testable import GerFin

@MainActor
struct AppEnvironmentTests {
    @Test func stubArgumentSelectsStubClientAndFreshSession() {
        let environment = AppEnvironment.make(arguments: [AppEnvironment.stubLaunchArgument], info: [:])
        #expect(environment.api is StubAPIClient)
        #expect(environment.session.isAuthenticated == false)
    }

    @Test func defaultSelectsLiveClient() {
        let environment = AppEnvironment.make(arguments: [], info: ["APIBaseURL": "http://localhost:3000/api/v1"])
        #expect(environment.api is LiveAPIClient)
    }

    @Test func readsBaseURLFromInfoDictionary() {
        let url = AppEnvironment.apiBaseURL(from: ["APIBaseURL": "http://localhost:3000/api/v1"])
        #expect(url.absoluteString == "http://localhost:3000/api/v1")
    }
}
