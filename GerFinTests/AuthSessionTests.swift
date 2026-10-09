import Foundation
import Synchronization
import Testing
@testable import GerFin

struct AuthSessionTests {
    /// Counts refresh calls and replays a scripted outcome.
    final class Refresher: Sendable {
        let calls = Mutex(0)
        let outcome: Mutex<Result<LoginResponse, APIError>>
        let delay: Duration

        init(_ outcome: Result<LoginResponse, APIError>, delay: Duration = .zero) {
            self.outcome = Mutex(outcome)
            self.delay = delay
        }

        func callAsFunction(_ token: String) async throws -> LoginResponse {
            calls.withLock { $0 += 1 }
            if delay > .zero { try await Task.sleep(for: delay) }
            return try outcome.withLock { $0 }.get()
        }
    }

    final class Flag: Sendable {
        let raised = Mutex(false)
    }

    static let now = Date(timeIntervalSince1970: 1_800_000_000)
    static let rotated = LoginResponse(accessToken: "new-access", refreshToken: "new-refresh", expiresIn: 3600)

    private func makeSession(tokens: TokenPair?, refresher: Refresher, flag: Flag = Flag())
        -> (AuthSession, InMemoryTokenStore) {
        let store = InMemoryTokenStore(tokens: tokens)
        let session = AuthSession(store: store, now: { Self.now },
                                  onNeedsSignIn: { flag.raised.withLock { $0 = true } },
                                  refresher: { try await refresher($0) })
        return (session, store)
    }

    @Test func freshTokenIsReturnedWithoutRefreshing() async throws {
        let refresher = Refresher(.success(Self.rotated))
        let (session, _) = makeSession(tokens: TokenPair(accessToken: "a", refreshToken: "r",
                                                         accessExpiresAt: Self.now.addingTimeInterval(600)),
                                       refresher: refresher)

        #expect(try await session.validAccessToken() == "a")
        #expect(refresher.calls.withLock { $0 } == 0)
    }

    @Test func expiringTokenIsRefreshedAndStored() async throws {
        let refresher = Refresher(.success(Self.rotated))
        let (session, store) = makeSession(tokens: TokenPair(accessToken: "a", refreshToken: "r",
                                                             accessExpiresAt: Self.now.addingTimeInterval(30)),
                                           refresher: refresher)

        #expect(try await session.validAccessToken() == "new-access")
        #expect(store.read() == TokenPair(accessToken: "new-access", refreshToken: "new-refresh",
                                          accessExpiresAt: Self.now.addingTimeInterval(3600)))
    }

    @Test func concurrentCallersShareOneRefresh() async throws {
        let refresher = Refresher(.success(Self.rotated), delay: .milliseconds(100))
        let (session, _) = makeSession(tokens: TokenPair(accessToken: "a", refreshToken: "r"), refresher: refresher)

        async let first = session.refreshAfterUnauthorized(rejected: nil)
        async let second = session.refreshAfterUnauthorized(rejected: nil)
        let tokens = try await [first, second]

        #expect(tokens == ["new-access", "new-access"])
        #expect(refresher.calls.withLock { $0 } == 1)
    }

    @Test func rejectedRefreshAsksForSignInAndKeepsTokens() async {
        let flag = Flag()
        let pair = TokenPair(accessToken: "a", refreshToken: "r")
        let (session, store) = makeSession(tokens: pair, refresher: Refresher(.failure(.unauthorized)), flag: flag)

        await #expect(throws: APIError.unauthorized) { try await session.refreshAfterUnauthorized(rejected: nil) }
        #expect(flag.raised.withLock { $0 })
        #expect(store.read() == pair)
    }

    @Test func networkFailureDuringRefreshIsNotASignInProblem() async {
        let flag = Flag()
        let (session, _) = makeSession(tokens: TokenPair(accessToken: "a", refreshToken: "r"),
                                       refresher: Refresher(.failure(.network(.notConnectedToInternet))), flag: flag)

        await #expect(throws: APIError.network(.notConnectedToInternet)) { try await session.refreshAfterUnauthorized(rejected: nil) }
        #expect(flag.raised.withLock { $0 } == false)
    }

    @Test func missingRefreshTokenAsksForSignIn() async throws {
        let flag = Flag()
        let (session, _) = makeSession(tokens: TokenPair(accessToken: "legacy"), refresher: Refresher(.success(Self.rotated)),
                                       flag: flag)

        #expect(try await session.validAccessToken() == "legacy")
        await #expect(throws: APIError.unauthorized) { try await session.refreshAfterUnauthorized(rejected: nil) }
        #expect(flag.raised.withLock { $0 })
    }

    @Test func signedOutHasNoToken() async throws {
        let (session, _) = makeSession(tokens: nil, refresher: Refresher(.success(Self.rotated)))
        #expect(try await session.validAccessToken() == nil)
    }

    @Test func lateUnauthorizedAfterRefreshDoesNotRotateAgain() async throws {
        let refresher = Refresher(.success(Self.rotated))
        let (session, _) = makeSession(tokens: TokenPair(accessToken: "a", refreshToken: "r",
                                                         accessExpiresAt: Self.now.addingTimeInterval(30)),
                                       refresher: refresher)

        #expect(try await session.validAccessToken() == "new-access")
        #expect(try await session.refreshAfterUnauthorized(rejected: "a") == "new-access")
        #expect(refresher.calls.withLock { $0 } == 1)
    }

    @Test func validAccessTokenWaitsForInFlightRefresh() async throws {
        let refresher = Refresher(.success(Self.rotated), delay: .milliseconds(100))
        let (session, _) = makeSession(tokens: TokenPair(accessToken: "a", refreshToken: "r"), refresher: refresher)

        async let refreshed = session.refreshAfterUnauthorized(rejected: "a")
        try await Task.sleep(for: .milliseconds(20))
        async let valid = session.validAccessToken()
        let results = try await [refreshed, valid]

        #expect(results == ["new-access", "new-access"])
        #expect(refresher.calls.withLock { $0 } == 1)
    }

    private struct FailingSaveStore: TokenStore {
        let initial: TokenPair
        func read() -> TokenPair? { initial }
        func save(_ tokens: TokenPair) throws { throw KeychainError(status: errSecIO) }
        func delete() {}
    }

    @Test func rotatedPairIsReturnedEvenIfSavingFails() async throws {
        let refresher = Refresher(.success(Self.rotated))
        let session = AuthSession(store: FailingSaveStore(initial: TokenPair(accessToken: "a", refreshToken: "r")),
                                  now: { Self.now }, onNeedsSignIn: {}, refresher: { try await refresher($0) })

        #expect(try await session.refreshAfterUnauthorized(rejected: "a") == "new-access")
        #expect(try await session.validAccessToken() == "new-access")
        #expect(refresher.calls.withLock { $0 } == 1)
    }
}
