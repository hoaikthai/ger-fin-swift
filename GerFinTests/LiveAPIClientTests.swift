import Foundation
import Testing

@testable import GerFin

@Suite(.serialized)
struct LiveAPIClientTests {
    actor FakeTokens: AccessTokenProvider {
        var token: String?
        var refreshes = 0
        var refreshError: APIError?

        init(token: String?) { self.token = token }

        func validAccessToken() async throws -> String? { token }

        func refreshAfterUnauthorized(rejected: String?) async throws -> String {
            refreshes += 1
            if let refreshError { throw refreshError }
            token = "fresh"
            return "fresh"
        }

        func failRefresh(with error: APIError) { refreshError = error }
    }

    private let profileJSON = #"{"id":"u1","email":"a@b.co"}"#
    private let unauthorizedJSON = #"{"statusCode":401,"message":"Unauthorized","error":"Unauthorized"}"#

    private func makeClient(
        token: String? = "tok", base: String = "http://localhost:3000/api/v1", appVersion: String? = nil
    ) -> (LiveAPIClient, FakeTokens) {
        StubURLProtocol.reset()
        let tokens = FakeTokens(token: token)
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [StubURLProtocol.self]
        return (
            LiveAPIClient(
                baseURL: URL(string: base)!, tokens: tokens, session: URLSession(configuration: configuration), appVersion: appVersion),
            tokens
        )
    }

    private var sentAuthorizations: [String?] {
        StubURLProtocol.requests.withLock { $0.map { $0.value(forHTTPHeaderField: "Authorization") } }
    }

    @Test func sendsAppVersionHeader() async throws {
        let (client, _) = makeClient(appVersion: "1.2 (34)")
        StubURLProtocol.respond(status: 200, body: profileJSON)
        _ = try await client.send(Endpoints.me())
        let request = try #require(StubURLProtocol.lastRequest)
        #expect(request.value(forHTTPHeaderField: "X-App-Version") == "1.2 (34)")
    }

    @Test func omitsAppVersionHeaderWhenNilOrEmpty() async throws {
        for version in [nil, ""] as [String?] {
            let (client, _) = makeClient(appVersion: version)
            StubURLProtocol.respond(status: 200, body: profileJSON)
            _ = try await client.send(Endpoints.me())
            let request = try #require(StubURLProtocol.lastRequest)
            #expect(request.value(forHTTPHeaderField: "X-App-Version") == nil)
        }
    }

    @Test func sendsBearerTokenOnAuthenticatedEndpoint() async throws {
        let (client, _) = makeClient()
        StubURLProtocol.respond(status: 200, body: profileJSON)

        let profile = try await client.send(Endpoints.me())

        #expect(profile == UserProfile(id: "u1", email: "a@b.co"))
        let request = try #require(StubURLProtocol.lastRequest)
        #expect(request.url?.absoluteString == "http://localhost:3000/api/v1/users/me")
        #expect(request.httpMethod == "GET")
        #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer tok")
        #expect(request.value(forHTTPHeaderField: "Accept") == "application/json")
    }

    @Test func omitsTokenOnLoginAndSendsJSON() async throws {
        let (client, _) = makeClient()
        StubURLProtocol.respond(status: 200, body: #"{"access_token":"new","refresh_token":"r","expires_in":3600}"#)

        let result = try await client.send(Endpoints.login(email: "a@b.co", password: "pw"))

        #expect(result == LoginResponse(accessToken: "new", refreshToken: "r", expiresIn: 3600))
        let request = try #require(StubURLProtocol.lastRequest)
        #expect(request.httpMethod == "POST")
        #expect(request.value(forHTTPHeaderField: "Authorization") == nil)
        #expect(request.value(forHTTPHeaderField: "Content-Type") == "application/json")
    }

    @Test func appendsQueryItems() async throws {
        let (client, _) = makeClient()
        StubURLProtocol.respond(
            status: 200,
            body:
                #"{"changes":{"accounts":[],"categories":[],"transactions":[],"budgets":[],"recurringTransactions":[],"userSettings":[]},"deleted":[],"cursor":0,"hasMore":false}"#
        )

        _ = try await client.send(Endpoints.syncChanges(cursor: 7))

        #expect(StubURLProtocol.lastRequest?.url?.absoluteString == "http://localhost:3000/api/v1/sync/changes?cursor=7&limit=500")
    }

    @Test func sendsPatchAndDeleteMethods() async throws {
        let (client, _) = makeClient()
        StubURLProtocol.respond(status: 200, body: #"{"message":"ok"}"#)

        _ = try await client.send(Endpoints.push(.delete, "accounts/a1", body: nil))

        #expect(StubURLProtocol.lastRequest?.httpMethod == "DELETE")
    }

    @Test func toleratesTrailingSlashInBaseURL() {
        let (client, _) = makeClient(base: "http://localhost:3000/api/v1/")
        let request = client.makeRequest(for: Endpoints.me(), token: nil)
        #expect(request.url?.absoluteString == "http://localhost:3000/api/v1/users/me")
    }

    @Test func multipartEndpointSendsItsContentTypeAndTimeout() {
        let (client, _) = makeClient()
        let endpoint = ImportEndpoints.preview(
            source: "moneylover", file: Data("abc".utf8), filename: "a.xlsx", timeZone: "UTC", decisions: ImportDecisions())

        let request = client.makeRequest(for: endpoint, token: "tok")

        #expect(request.value(forHTTPHeaderField: "Content-Type") == endpoint.contentType)
        #expect(request.value(forHTTPHeaderField: "Content-Type")?.hasPrefix("multipart/form-data; boundary=") == true)
        #expect(request.timeoutInterval == 120)
        #expect(request.httpBody == endpoint.body)
        #expect(request.value(forHTTPHeaderField: "Accept") == "application/json")
    }

    @Test func jsonEndpointKeepsJSONContentTypeAndDefaultTimeout() {
        let (client, _) = makeClient()

        let request = client.makeRequest(for: Endpoints.login(email: "a@b.co", password: "pw"), token: nil)

        #expect(request.value(forHTTPHeaderField: "Content-Type") == "application/json")
        #expect(request.timeoutInterval == 30)
    }

    @Test func bodylessEndpointSendsNoContentType() {
        let (client, _) = makeClient()
        let request = client.makeRequest(for: Endpoints.me(), token: nil)
        #expect(request.value(forHTTPHeaderField: "Content-Type") == nil)
    }

    struct ThreadProbe: Decodable, Sendable {
        let decodedOnMainThread: Bool

        init(from decoder: any Decoder) throws {
            decodedOnMainThread = Thread.isMainThread
        }
    }

    @MainActor
    @Test func liveClientDecodesOffMainActor() async throws {
        let (client, _) = makeClient()
        StubURLProtocol.respond(status: 200, body: "{}")

        let probe = try await client.send(Endpoint<ThreadProbe>(method: .get, path: "probe"))

        #expect(probe.decodedOnMainThread == false)
    }

    @Test func unauthorizedRefreshesOnceAndRetriesWithNewToken() async throws {
        let (client, tokens) = makeClient()
        StubURLProtocol.respond(sequence: [(401, unauthorizedJSON), (200, profileJSON)])

        let profile = try await client.send(Endpoints.me())

        #expect(profile.id == "u1")
        #expect(await tokens.refreshes == 1)
        #expect(sentAuthorizations == ["Bearer tok", "Bearer fresh"])
    }

    @Test func secondUnauthorizedIsReturnedWithoutLooping() async {
        let (client, tokens) = makeClient()
        StubURLProtocol.respond(status: 401, body: unauthorizedJSON)

        await #expect(throws: APIError.unauthorized) { try await client.send(Endpoints.me()) }
        #expect(await tokens.refreshes == 1)
        #expect(sentAuthorizations.count == 2)
    }

    @Test func rejectedRefreshSurfacesUnauthorized() async {
        let (client, tokens) = makeClient()
        await tokens.failRefresh(with: .unauthorized)
        StubURLProtocol.respond(status: 401, body: unauthorizedJSON)

        await #expect(throws: APIError.unauthorized) { try await client.send(Endpoints.me()) }
        #expect(sentAuthorizations.count == 1)
    }

    @Test func unauthorizedOnLoginDoesNotRefresh() async {
        let (client, tokens) = makeClient()
        StubURLProtocol.respond(status: 401, body: #"{"statusCode":401,"message":"invalid credentials","error":"Unauthorized"}"#)

        await #expect(throws: APIError.unauthorized) { try await client.send(Endpoints.login(email: "a@b.co", password: "x")) }
        #expect(await tokens.refreshes == 0)
    }

    @Test func serverErrorCarriesMessage() async {
        let (client, _) = makeClient()
        StubURLProtocol.respond(status: 409, body: #"{"statusCode":409,"message":"email already exists","error":"Conflict"}"#)

        await #expect(throws: APIError.server(status: 409, message: "email already exists")) {
            try await client.send(Endpoints.register(email: "a@b.co", password: "secret", name: PersonName(fullName: "A")))
        }
    }

    @Test func arrayMessagesAreJoined() async {
        let (client, _) = makeClient()
        StubURLProtocol.respond(status: 400, body: #"{"statusCode":400,"message":["a","b"],"error":"Bad Request"}"#)

        await #expect(throws: APIError.server(status: 400, message: "a\nb")) { try await client.send(Endpoints.me()) }
    }

    @Test func nonJSONErrorBodyFallsBackToStatusText() async {
        let (client, _) = makeClient()
        StubURLProtocol.respond(status: 502, body: "<html>Bad Gateway</html>")

        let expected = APIError.server(status: 502, message: HTTPURLResponse.localizedString(forStatusCode: 502))
        await #expect(throws: expected) { try await client.send(Endpoints.me()) }
    }

    @Test func timeoutMapsToNetworkError() async {
        let (client, _) = makeClient()
        StubURLProtocol.fail(with: URLError(.timedOut))

        await #expect(throws: APIError.network(.timedOut)) { try await client.send(Endpoints.me()) }
    }

    @Test func malformedSuccessBodyIsDecodingError() async {
        let (client, _) = makeClient()
        StubURLProtocol.respond(status: 200, body: #"{"unexpected":true}"#)

        do {
            _ = try await client.send(Endpoints.me())
            Issue.record("Expected a decoding error")
        } catch let error as APIError {
            guard case .decoding = error else {
                Issue.record("Expected .decoding, got \(error)")
                return
            }
        } catch {
            Issue.record("Expected APIError, got \(error)")
        }
    }

    @Test func retryableErrors() {
        #expect(APIError.network(.notConnectedToInternet).isRetryable)
        #expect(APIError.server(status: 503, message: "").isRetryable)
        #expect(APIError.server(status: 422, message: "").isRetryable == false)
        #expect(APIError.unauthorized.isRetryable == false)
    }
}
