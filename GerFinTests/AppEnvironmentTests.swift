import Foundation
import Testing
@testable import GerFin

@MainActor
struct AppEnvironmentTests {
    @Test func stubArgumentSelectsStubClientAndFreshSession() throws {
        let environment = AppEnvironment.make(arguments: [AppEnvironment.stubLaunchArgument], info: [:])
        #expect(environment.api is StubAPIClient)
        #expect(environment.session.isAuthenticated == false)
        #expect(try environment.store.records(.account).isEmpty)
    }

    @Test func defaultSelectsLiveClient() {
        let environment = AppEnvironment.make(arguments: [], info: ["APIBaseURL": "http://localhost:3000/api/v1"])
        #expect(environment.api is LiveAPIClient)
    }

    @Test func readsBaseURLFromInfoDictionary() {
        let url = AppEnvironment.apiBaseURL(from: ["APIBaseURL": "http://localhost:3000/api/v1"])
        #expect(url.absoluteString == "http://localhost:3000/api/v1")
    }

    @Test func signedInOfflineStubOpensSeededData() throws {
        let environment = AppEnvironment.make(arguments: [AppEnvironment.stubLaunchArgument,
                                                          AppEnvironment.signedInLaunchArgument,
                                                          AppEnvironment.offlineLaunchArgument], info: [:])
        #expect(environment.session.isAuthenticated)
        #expect(environment.network.isOnline == false)
        #expect(try environment.reader.lastSyncedAt() != nil)
        #expect(try environment.reader.all(AccountDTO.self).map(\.balance) == [25_430_000])
    }

    @Test func reconnectingWhileSignedOutDoesNotSync() async throws {
        let environment = AppEnvironment.make(arguments: [AppEnvironment.stubLaunchArgument,
                                                          AppEnvironment.offlineLaunchArgument], info: [:])
        let api = try #require(environment.api as? StubAPIClient)
        let network = try #require(environment.network as? FixedNetworkMonitor)

        network.isOnline = true
        try await Task.sleep(for: .milliseconds(300))

        #expect(api.requests.isEmpty)
        #expect(environment.session.needsSignIn == false)
    }
}
