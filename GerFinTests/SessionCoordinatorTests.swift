import Foundation
import Testing

@testable import GerFin

@MainActor
struct SessionCoordinatorTests {
    let api = StubAPIClient()
    let tokens = InMemoryTokenStore()
    let session: SessionStore
    let store: LocalStore
    let coordinator: SessionCoordinator

    init() throws {
        session = SessionStore(tokenStore: tokens)
        store = try Fixtures.store()
        coordinator = SessionCoordinator(
            api: api, session: session, store: store,
            now: { Date(timeIntervalSince1970: 1_800_000_000) })
    }

    private let login = LoginResponse(accessToken: "a", refreshToken: "r", expiresIn: 3600)

    private func seedOwner(_ owner: String) throws {
        try Fixtures.seed(store, [Fixtures.account("a1")])
        try ChangeWriter(store: store).create(Fixtures.transaction("t1"), body: .object([:]))
        try store.state().ownerUserId = owner
        try store.save()
    }

    @Test func firstSignInStoresTokensAndOwner() async throws {
        var signedIn = false
        coordinator.onSignedIn = { signedIn = true }

        try await coordinator.signIn(with: login)

        #expect(
            tokens.read()
                == TokenPair(
                    accessToken: "a", refreshToken: "r",
                    accessExpiresAt: Date(timeIntervalSince1970: 1_800_003_600)))
        #expect(session.isAuthenticated)
        #expect(try store.state().ownerUserId == "demo-user")
        #expect(signedIn)
    }

    @Test func sameUserKeepsDataAndQueuedChanges() async throws {
        try seedOwner("demo-user")

        try await coordinator.signIn(with: login)

        #expect(try store.record(.account, id: "a1") != nil)
        #expect(try store.changes().count == 1)
    }

    @Test func differentUserWipesFirst() async throws {
        try seedOwner("someone-else")

        try await coordinator.signIn(with: login)

        #expect(try store.records(.account).isEmpty)
        #expect(try store.changes().isEmpty)
        #expect(try store.state().ownerUserId == "demo-user")
    }

    @Test func profileFailureSignsOutAndKeepsData() async throws {
        try seedOwner("demo-user")
        api.setReply(.failure(.network(.notConnectedToInternet)), for: "users/me")

        await #expect(throws: APIError.network(.notConnectedToInternet)) { try await coordinator.signIn(with: login) }

        #expect(session.isAuthenticated == false)
        #expect(tokens.read() == nil)
        #expect(try store.changes().count == 1)
    }

    @Test func beforeWipeRunsBeforeEveryWipe() async throws {
        var calls = 0
        coordinator.beforeWipe = { calls += 1 }

        try await coordinator.signIn(with: login)
        #expect(calls == 1)

        try await coordinator.signIn(with: login)
        #expect(calls == 1)

        try seedOwner("demo-user")
        try await coordinator.logOut()
        #expect(calls == 2)
        #expect(try store.records(.account).isEmpty)
        #expect(session.isAuthenticated == false)
    }

    @Test func afterWipeRunsAfterEveryWipe() async throws {
        var calls = 0
        var dataLeftAtCall = true
        coordinator.afterWipe = {
            calls += 1
            dataLeftAtCall = (try? self.store.records(.account).isEmpty) == false
        }

        try seedOwner("someone-else")
        try await coordinator.signIn(with: login)
        #expect(calls == 1)
        #expect(dataLeftAtCall == false)

        try await coordinator.signIn(with: login)
        #expect(calls == 1)

        try seedOwner("demo-user")
        try await coordinator.logOut()
        #expect(calls == 2)
        #expect(dataLeftAtCall == false)
    }

    @Test func profileFailureDoesNotRunAfterWipe() async throws {
        var calls = 0
        coordinator.afterWipe = { calls += 1 }
        try seedOwner("someone-else")
        api.setReply(.failure(.network(.notConnectedToInternet)), for: "users/me")

        await #expect(throws: APIError.network(.notConnectedToInternet)) { try await coordinator.signIn(with: login) }

        #expect(calls == 0)
    }

    @Test func environmentLogOutClearsTheShortcutLog() async throws {
        let environment = AppEnvironment.make(
            arguments: [AppEnvironment.stubLaunchArgument, AppEnvironment.signedInLaunchArgument], info: [:])
        environment.shortcutLog.append(Self.shortcutEntry())

        try await environment.coordinator.logOut()

        #expect(environment.shortcutLog.entries.isEmpty)
    }

    @Test func environmentSignInAsAnotherUserClearsTheShortcutLog() async throws {
        let environment = AppEnvironment.make(
            arguments: [AppEnvironment.stubLaunchArgument, AppEnvironment.signedInLaunchArgument], info: [:])
        try environment.store.state().ownerUserId = "someone-else"
        try environment.store.save()
        environment.shortcutLog.append(Self.shortcutEntry())

        try await environment.coordinator.signIn(with: login)

        #expect(environment.shortcutLog.entries.isEmpty)
    }

    @Test func environmentForcedSignInKeepsTheShortcutLog() async throws {
        let environment = AppEnvironment.make(
            arguments: [AppEnvironment.stubLaunchArgument, AppEnvironment.signedInLaunchArgument], info: [:])
        let entry = Self.shortcutEntry()
        environment.shortcutLog.append(entry)

        environment.session.needsSignIn = true
        try await environment.coordinator.signIn(with: login)

        #expect(environment.shortcutLog.entries == [entry])
    }

    private static func shortcutEntry() -> ShortcutRunEntry {
        ShortcutRunEntry(
            id: UUID(), date: Date(timeIntervalSince1970: 1_800_000_000), action: .notification, input: "Debit 1 VND",
            accountName: "Cash", result: .failed(message: "No amount"))
    }

    @Test func logOutSendsRefreshTokenThenWipes() async throws {
        try await coordinator.signIn(with: login)
        try seedOwner("demo-user")
        #expect(try coordinator.hasUnsyncedChanges())

        try await coordinator.logOut()

        let request = try #require(api.requests.last)
        #expect(request.path == "auth/logout")
        let body = try JSONSerialization.jsonObject(with: try #require(request.body)) as? [String: String]
        #expect(body == ["refresh_token": "r"])
        #expect(session.isAuthenticated == false)
        #expect(try store.records(.account).isEmpty)
        #expect(try coordinator.hasUnsyncedChanges() == false)
    }

    @Test func logOutStillSignsOutWhenServerIsUnreachable() async throws {
        try await coordinator.signIn(with: login)
        api.setReply(.failure(.network(.notConnectedToInternet)), for: "auth/logout")

        try await coordinator.logOut()

        #expect(session.isAuthenticated == false)
    }

    @Test func logOutDoesNotWaitForTheServer() async throws {
        try await coordinator.signIn(with: login)
        api.setOnSend { request in
            if request.path == "auth/logout" { try? await Task.sleep(for: .seconds(10)) }
        }

        let started = ContinuousClock.now
        try await coordinator.logOut()

        #expect(ContinuousClock.now - started < SessionCoordinator.serverLogoutTimeout + .seconds(2))
        #expect(session.isAuthenticated == false)
    }
}
