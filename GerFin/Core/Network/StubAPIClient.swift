import Foundation
import Synchronization

/// Canned API used by previews, UI tests (`-uiTestStubAPI`) and view-model tests.
final class StubAPIClient: APIClient {
    enum Reply: Sendable {
        case json(String)
        case failure(APIError)
    }

    struct Request: Equatable, Sendable {
        let path: String
        let body: Data?
    }

    private let replies: Mutex<[String: Reply]>
    private let log = Mutex<[Request]>([])

    init(replies: [String: Reply] = StubAPIClient.demoReplies) {
        self.replies = Mutex(replies)
    }

    var requests: [Request] { log.withLock { $0 } }

    func setReply(_ reply: Reply, for path: String) {
        replies.withLock { $0[path] = reply }
    }

    func send<Response>(_ endpoint: Endpoint<Response>) async throws -> Response {
        log.withLock { $0.append(Request(path: endpoint.path, body: endpoint.body)) }
        switch replies.withLock({ $0[endpoint.path] }) {
        case .failure(let error):
            throw error
        case .json(let json):
            do {
                return try JSONCoding.makeDecoder().decode(Response.self, from: Data(json.utf8))
            } catch {
                throw APIError.decoding(String(describing: error))
            }
        case nil:
            throw APIError.server(status: 404, message: "No stub for \(endpoint.path)")
        }
    }
}

extension StubAPIClient {
    static let demoReplies: [String: Reply] = [
        "auth/login": .json(#"{"access_token":"demo-token","refresh_token":"demo-refresh","expires_in":3600}"#),
        "users/me": .json(#"{"id":"demo-user","email":"demo@gerfin.app"}"#),
        "auth/logout": .json(#"{"message":"Logged out"}"#),
        "auth/register": .json(#"{"message":"If this email is not already registered, an account has been created."}"#),
        "reports/net-worth": .json(#"{"total":25430000,"baseCurrency":"VND","accounts":[]}"#),
        "reports/cash-flow": .json(#"{"period":{"from":"2026-10-01","to":"2026-10-06"},"actual":{"income":8500000,"expense":-6200000,"net":2300000},"projected":{"income":0,"expense":0,"net":0},"recurring":{"income":0,"expense":0}}"#),
        "budgets": .json(#"[{"id":"b1","categoryId":null,"periodType":"monthly","isActive":true}]"#),
        "budgets/b1": .json(#"{"currency":"VND","progress":{"remaining":1800000}}"#),
        "transactions": .json(#"""
        [
          {"id":"t1","type":"income","amount":8500000,"description":"Salary Payment","category":{"name":"Salary"},"transactionDate":"2026-10-05T09:00:00Z","baseCurrency":"VND"},
          {"id":"t2","type":"expense","amount":-450000,"description":"Grocery Shopping","category":{"name":"Food & Dining"},"transactionDate":"2026-10-04T09:00:00Z","baseCurrency":"VND"},
          {"id":"t3","type":"expense","amount":-850000,"description":"Electric Bill","category":{"name":"Utilities"},"transactionDate":"2026-10-03T09:00:00Z","baseCurrency":"VND"},
          {"id":"t4","type":"expense","amount":-75000,"description":"Coffee Shop","category":{"name":"Coffee"},"transactionDate":"2026-10-03T08:00:00Z","baseCurrency":"VND"},
          {"id":"t5","type":"income","amount":1200000,"description":"Freelance Project","category":{"name":"Freelance"},"transactionDate":"2026-10-02T09:00:00Z","baseCurrency":"VND"}
        ]
        """#),
    ]
}
