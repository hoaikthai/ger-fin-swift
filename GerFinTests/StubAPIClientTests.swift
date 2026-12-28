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
    }

    @Test func recordsRequestsInOrder() async throws {
        let api = StubAPIClient()
        _ = try await api.send(Endpoints.me())
        _ = try await api.send(Endpoints.exchangeRates())
        #expect(api.requests.map(\.path) == ["users/me", "currencies/rates"])
    }

    @Test func failureReplyThrows() async {
        let api = StubAPIClient()
        api.setReply(.failure(.network(.timedOut)), for: "users/me")
        await #expect(throws: APIError.network(.timedOut)) { try await api.send(Endpoints.me()) }
    }

    @Test func missingStubIs404() async {
        let api = StubAPIClient(replies: [:])
        await #expect(throws: APIError.server(status: 404, message: "No stub for currencies/rates")) {
            try await api.send(Endpoints.exchangeRates())
        }
    }

    @Test func methodSpecificReplyWinsOverPathReply() async throws {
        let api = StubAPIClient(replies: [
            "transactions/t1": .json(#"{"a":1}"#),
            "DELETE transactions/t1": .json(#"{"deleted":true}"#),
        ])
        #expect(try await api.send(Endpoints.push(.delete, "transactions/t1", body: nil)) == .object(["deleted": .bool(true)]))
        #expect(try await api.send(Endpoints.push(.patch, "transactions/t1", body: nil)) == .object(["a": .number(1)]))
        #expect(api.requests.map(\.method) == [.delete, .patch])
    }

    @Test func replySequencePlaysInOrderThenRepeatsLast() async throws {
        let api = StubAPIClient(replies: [:])
        api.setReplies([.failure(.network(.timedOut)), .json("{}")], for: "users/settings")
        await #expect(throws: APIError.network(.timedOut)) {
            try await api.send(Endpoints.push(.patch, "users/settings", body: nil))
        }
        #expect(try await api.send(Endpoints.push(.patch, "users/settings", body: nil)) == .object([:]))
        #expect(try await api.send(Endpoints.push(.patch, "users/settings", body: nil)) == .object([:]))
    }

    @Test func demoFeedDecodesAndSeeds() async throws {
        let api = StubAPIClient()
        let page = try await api.send(Endpoints.syncChanges(cursor: 0))
        #expect(page.hasMore == false)
        #expect(page.changes.transactions.count == 5)
        #expect(page.changes.events.count == 2)
        #expect(page.changes.events.filter(\.isArchived).count == 1)
        #expect(page.changes.transactions.contains { $0.eventId != nil })
        #expect(try await api.send(Endpoints.exchangeRates()).isEmpty)

        let store = try await MainActor.run { try LocalStore(inMemory: true) }
        try await MainActor.run {
            try DemoData.seed(store, now: .now)
            #expect(try store.records(.transaction).count == 5)
            #expect(try store.records(.event).count == 2)
            #expect(try store.state().ownerUserId == "demo-user")
        }
    }
}
