import Foundation
import Testing
@testable import GerFin

@MainActor
@Suite(.serialized)
struct LiveAPIClientTests {
    private let netWorthJSON = #"{"total":25430000,"baseCurrency":"VND","accounts":[]}"#

    private func makeClient(token: String? = "tok", base: String = "http://localhost:3000/api/v1") -> (LiveAPIClient, SessionStore) {
        let store = InMemoryTokenStore(token: token)
        let session = SessionStore(tokenStore: store)
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [StubURLProtocol.self]
        let client = LiveAPIClient(
            baseURL: URL(string: base)!,
            tokenStore: store,
            session: URLSession(configuration: configuration),
            onUnauthorized: { await session.logout() }
        )
        return (client, session)
    }

    private var lastRequest: URLRequest? { StubURLProtocol.lastRequest.withLock { $0 } }

    @Test func sendsBearerTokenOnAuthenticatedEndpoint() async throws {
        StubURLProtocol.respond(status: 200, body: netWorthJSON)
        let (client, _) = makeClient()

        let result = try await client.send(Endpoints.netWorth())

        #expect(result == NetWorth(total: 25_430_000, baseCurrency: "VND"))
        #expect(lastRequest?.url?.absoluteString == "http://localhost:3000/api/v1/reports/net-worth")
        #expect(lastRequest?.httpMethod == "GET")
        #expect(lastRequest?.value(forHTTPHeaderField: "Authorization") == "Bearer tok")
        #expect(lastRequest?.value(forHTTPHeaderField: "Accept") == "application/json")
    }

    @Test func omitsTokenOnLoginAndSendsJSON() async throws {
        StubURLProtocol.respond(status: 200, body: #"{"access_token":"new"}"#)
        let (client, _) = makeClient()

        let result = try await client.send(Endpoints.login(email: "a@b.co", password: "pw"))

        #expect(result.accessToken == "new")
        #expect(lastRequest?.httpMethod == "POST")
        #expect(lastRequest?.value(forHTTPHeaderField: "Authorization") == nil)
        #expect(lastRequest?.value(forHTTPHeaderField: "Content-Type") == "application/json")
    }

    @Test func appendsQueryItems() async throws {
        StubURLProtocol.respond(status: 200, body: "[]")
        let (client, _) = makeClient()

        _ = try await client.send(Endpoints.monthTransactions())

        #expect(lastRequest?.url?.absoluteString == "http://localhost:3000/api/v1/transactions?period=month")
    }

    @Test func toleratesTrailingSlashInBaseURL() {
        let (client, _) = makeClient(base: "http://localhost:3000/api/v1/")
        let request = client.makeRequest(for: Endpoints.budget(id: "b1"))
        #expect(request.url?.absoluteString == "http://localhost:3000/api/v1/budgets/b1")
    }

    @Test func unauthorizedOnAuthenticatedEndpointLogsOut() async {
        StubURLProtocol.respond(status: 401, body: #"{"statusCode":401,"message":"Unauthorized","error":"Unauthorized"}"#)
        let (client, session) = makeClient()
        #expect(session.isAuthenticated)

        await #expect(throws: APIError.unauthorized) { try await client.send(Endpoints.netWorth()) }
        #expect(session.isAuthenticated == false)
    }

    @Test func unauthorizedOnLoginKeepsSession() async {
        StubURLProtocol.respond(status: 401, body: #"{"statusCode":401,"message":"invalid credentials","error":"Unauthorized"}"#)
        let (client, session) = makeClient()

        await #expect(throws: APIError.unauthorized) { try await client.send(Endpoints.login(email: "a@b.co", password: "x")) }
        #expect(session.isAuthenticated)
    }

    @Test func serverErrorCarriesMessage() async {
        StubURLProtocol.respond(status: 409, body: #"{"statusCode":409,"message":"email already exists","error":"Conflict"}"#)
        let (client, _) = makeClient()

        await #expect(throws: APIError.server(status: 409, message: "email already exists")) {
            try await client.send(Endpoints.register(email: "a@b.co", password: "secret", name: PersonName(fullName: "A")))
        }
    }

    @Test func arrayMessagesAreJoined() async {
        StubURLProtocol.respond(status: 400, body: #"{"statusCode":400,"message":["a","b"],"error":"Bad Request"}"#)
        let (client, _) = makeClient()

        await #expect(throws: APIError.server(status: 400, message: "a\nb")) { try await client.send(Endpoints.netWorth()) }
    }

    @Test func nonJSONErrorBodyFallsBackToStatusText() async {
        StubURLProtocol.respond(status: 502, body: "<html>Bad Gateway</html>")
        let (client, _) = makeClient()

        let expected = APIError.server(status: 502, message: HTTPURLResponse.localizedString(forStatusCode: 502))
        await #expect(throws: expected) { try await client.send(Endpoints.netWorth()) }
    }

    @Test func timeoutMapsToNetworkError() async {
        StubURLProtocol.fail(with: URLError(.timedOut))
        let (client, _) = makeClient()

        await #expect(throws: APIError.network(.timedOut)) { try await client.send(Endpoints.netWorth()) }
    }

    @Test func malformedSuccessBodyIsDecodingError() async {
        StubURLProtocol.respond(status: 200, body: #"{"unexpected":true}"#)
        let (client, _) = makeClient()

        do {
            _ = try await client.send(Endpoints.netWorth())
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
}
