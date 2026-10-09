import Foundation
import Testing
@testable import GerFin

struct StubAPIClientTests {
    @Test func demoRepliesDecodeForEveryEndpoint() async throws {
        let api = StubAPIClient()
        #expect(try await api.send(Endpoints.login(email: "a@b.co", password: "x")).accessToken == "demo-token")
        #expect(try await api.send(Endpoints.login(email: "a@b.co", password: "x")).refreshToken == "demo-refresh")
        #expect(try await api.send(Endpoints.me()).id == "demo-user")
        _ = try await api.send(Endpoints.logout(refreshToken: "demo-refresh"))
        _ = try await api.send(Endpoints.register(email: "a@b.co", password: "secret12", name: PersonName(fullName: "A")))
        #expect(try await api.send(Endpoints.netWorth()) == NetWorth(total: 25_430_000, baseCurrency: "VND"))
        #expect(try await api.send(Endpoints.cashFlow()).actual.net == 2_300_000)
        #expect(try await api.send(Endpoints.budgets()).first?.isOverallMonthly == true)
        #expect(try await api.send(Endpoints.budget(id: "b1")).progress.remaining == 1_800_000)
        let transactions = try await api.send(Endpoints.monthTransactions())
        #expect(transactions.count == 5)
        #expect(transactions.contains { $0.description == "Grocery Shopping" })
    }

    @Test func recordsRequestsInOrder() async throws {
        let api = StubAPIClient()
        _ = try await api.send(Endpoints.netWorth())
        _ = try await api.send(Endpoints.budgets())
        #expect(api.requests.map(\.path) == ["reports/net-worth", "budgets"])
    }

    @Test func failureReplyThrows() async {
        let api = StubAPIClient()
        api.setReply(.failure(.network(.timedOut)), for: "reports/net-worth")
        await #expect(throws: APIError.network(.timedOut)) { try await api.send(Endpoints.netWorth()) }
    }

    @Test func missingStubIs404() async {
        let api = StubAPIClient(replies: [:])
        await #expect(throws: APIError.server(status: 404, message: "No stub for budgets")) { try await api.send(Endpoints.budgets()) }
    }
}
