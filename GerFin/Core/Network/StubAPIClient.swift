import Foundation
import Synchronization

/// Canned API used by previews, UI tests (`-uiTestStubAPI`) and unit tests.
/// Replies are looked up by `"METHOD path"` first, then by `path`.
final class StubAPIClient: APIClient {
    enum Reply: Sendable {
        case json(String)
        case failure(APIError)
    }

    struct Request: Equatable, Sendable {
        let method: HTTPMethod
        let path: String
        let body: Data?
        var queryItems: [URLQueryItem] = []
    }

    typealias SendHook = @Sendable (Request) async -> Void

    private let replies: Mutex<[String: [Reply]]>
    private let log = Mutex<[Request]>([])
    private let hook = Mutex<SendHook?>(nil)

    init(replies: [String: Reply] = StubAPIClient.demoReplies) {
        self.replies = Mutex(replies.mapValues { [$0] })
    }

    var requests: [Request] { log.withLock { $0 } }

    func setReply(_ reply: Reply, for key: String) {
        setReplies([reply], for: key)
    }

    /// Replies in order; the last one repeats.
    func setReplies(_ sequence: [Reply], for key: String) {
        replies.withLock { $0[key] = sequence }
    }

    /// Runs before each reply is produced (tests use it to edit data mid-request).
    func setOnSend(_ hook: SendHook?) {
        self.hook.withLock { $0 = hook }
    }

    func send<Response>(_ endpoint: Endpoint<Response>) async throws -> Response {
        let request = Request(
            method: endpoint.method, path: endpoint.path, body: endpoint.body, queryItems: endpoint.queryItems)
        log.withLock { $0.append(request) }
        if let hook = hook.withLock({ $0 }) { await hook(request) }
        switch nextReply(for: request) {
        case .failure(let error):
            throw error
        case .json(let json):
            do {
                return try JSONCoding.decoder.decode(Response.self, from: Data(json.utf8))
            } catch {
                throw APIError.decoding(String(describing: error))
            }
        case nil:
            throw APIError.server(status: 404, message: "No stub for \(endpoint.path)")
        }
    }

    private func nextReply(for request: Request) -> Reply? {
        replies.withLock { replies in
            for key in ["\(request.method.rawValue) \(request.path)", request.path] {
                guard var queue = replies[key], let first = queue.first else { continue }
                if queue.count > 1 {
                    queue.removeFirst()
                    replies[key] = queue
                }
                return first
            }
            return nil
        }
    }
}

extension StubAPIClient {
    /// One complete `GET /sync/changes` page: the demo account, categories, budget and transactions.
    static let demoSyncJSON = #"""
        {
          "changes": {
            "accounts": [{"id":"acc-main","name":"Main","currency":"VND","balance":25430000,"initialBalance":17105000,"isActive":true}],
            "categories": [
              {"id":"cat-salary","name":"Salary","type":"income","isDefault":true,"userId":null,"parentId":null},
              {"id":"cat-food","name":"Food & Dining","type":"expense","isDefault":true,"userId":null,"parentId":null},
              {"id":"cat-utilities","name":"Utilities","type":"expense","isDefault":true,"userId":null,"parentId":null},
              {"id":"cat-coffee","name":"Coffee","type":"expense","isDefault":true,"userId":null,"parentId":null},
              {"id":"cat-freelance","name":"Freelance","type":"income","isDefault":true,"userId":null,"parentId":null},
              {"id":"cat-transfer-out","name":"Outgoing transfer","type":"expense","isDefault":true,"userId":null,"parentId":null},
              {"id":"cat-transfer-in","name":"Incoming transfer","type":"income","isDefault":true,"userId":null,"parentId":null}
            ],
            "transactions": [
              {"id":"t1","type":"income","amount":8500000,"description":"Salary Payment","categoryId":"cat-salary","accountId":"acc-main","transactionDate":"2026-10-05T09:00:00Z"},
              {"id":"t2","type":"expense","amount":-450000,"description":"Grocery Shopping","categoryId":"cat-food","accountId":"acc-main","transactionDate":"2026-10-04T09:00:00Z","eventId":"ev-trip"},
              {"id":"t3","type":"expense","amount":-850000,"description":"Electric Bill","categoryId":"cat-utilities","accountId":"acc-main","transactionDate":"2026-10-03T09:00:00Z","eventId":"ev-trip"},
              {"id":"t4","type":"expense","amount":-75000,"description":"Coffee Shop","categoryId":"cat-coffee","accountId":"acc-main","transactionDate":"2026-10-03T08:00:00Z","isExcludedFromReports":true},
              {"id":"t5","type":"income","amount":1200000,"description":"Freelance Project","categoryId":"cat-freelance","accountId":"acc-main","transactionDate":"2026-10-02T09:00:00Z"}
            ],
            "budgets": [{"id":"b1","seriesId":"s1","categoryId":null,"periodType":"monthly","periodStart":"2026-10-01T00:00:00Z","periodEnd":"2026-10-31T00:00:00Z","amount":8000000,"currency":"VND","carriedOver":0,"rollover":false,"isRepeating":true,"isActive":true}],
            "recurringTransactions": [],
            "events": [
              {"id":"ev-trip","name":"Autumn trip","startDate":"2026-10-01T00:00:00Z","endDate":"2026-10-09T00:00:00Z","isArchived":false},
              {"id":"ev-summer","name":"Summer holiday","startDate":"2026-07-01T00:00:00Z","endDate":"2026-07-14T00:00:00Z","isArchived":true}
            ],
            "userSettings": [{"id":"settings-demo","cashFlowMonths":3,"yearOverYearYears":2,"baseCurrency":"VND","defaultAccountId":null,"hiddenCategoryIds":[],"firstWeekday":0}]
          },
          "deleted": [],
          "cursor": 100,
          "hasMore": false
        }
        """#

    static let demoReplies: [String: Reply] = [
        "auth/login": .json(#"{"access_token":"demo-token","refresh_token":"demo-refresh","expires_in":3600}"#),
        "users/me": .json(#"{"id":"demo-user","email":"demo@gerfin.app"}"#),
        "auth/logout": .json(#"{"message":"Logged out"}"#),
        "auth/register": .json(#"{"message":"If this email is not already registered, an account has been created."}"#),
        "sync/changes": .json(StubAPIClient.demoSyncJSON),
        "currencies/rates": .json("[]"),
    ]
}
