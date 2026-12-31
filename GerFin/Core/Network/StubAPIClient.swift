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
              {"id":"cat-salary","name":"Salary","type":"income","isDefault":true,"userId":null,"parentId":null,"icon":"\#u{1F4BC}"},
              {"id":"cat-food","name":"Food & Dining","type":"expense","isDefault":true,"userId":null,"parentId":null,"icon":"\#u{1F37D}\#u{FE0F}"},
              {"id":"cat-utilities","name":"Bills & Utilities","type":"expense","isDefault":true,"userId":null,"parentId":null,"icon":"\#u{1F9FE}"},
              {"id":"cat-coffee","name":"Coffee","type":"expense","isDefault":true,"userId":null,"parentId":null,"icon":"\#u{2615}"},
              {"id":"cat-freelance","name":"Freelance","type":"income","isDefault":true,"userId":null,"parentId":null,"icon":"\#u{1F4BB}"},
              {"id":"cat-transfer-out","name":"Outgoing transfer","type":"expense","isDefault":true,"userId":null,"parentId":null,"icon":"\#u{2197}\#u{FE0F}"},
              {"id":"cat-transfer-in","name":"Incoming transfer","type":"income","isDefault":true,"userId":null,"parentId":null,"icon":"\#u{2199}\#u{FE0F}"},
              {"id":"cat-loan","name":"Loan","type":"expense","isDefault":true,"userId":null,"parentId":null,"icon":"\#u{1F4B8}"},
              {"id":"cat-debt-repayment","name":"Debt repayment","type":"expense","isDefault":true,"userId":null,"parentId":null,"icon":"\#u{1F4B3}"},
              {"id":"cat-debt","name":"Debt","type":"income","isDefault":true,"userId":null,"parentId":null,"icon":"\#u{1F91D}"},
              {"id":"cat-loan-collection","name":"Loan collection","type":"income","isDefault":true,"userId":null,"parentId":null,"icon":"\#u{1F4B0}"}
            ],
            "transactions": [
              {"id":"t1","type":"income","amount":8500000,"description":"Salary Payment","categoryId":"cat-salary","accountId":"acc-main","transactionDate":"2026-10-05T09:00:00Z"},
              {"id":"t2","type":"expense","amount":-450000,"description":"Grocery Shopping","categoryId":"cat-food","accountId":"acc-main","transactionDate":"2026-10-04T09:00:00Z","eventId":"ev-trip"},
              {"id":"t3","type":"expense","amount":-850000,"description":"Electric Bill","categoryId":"cat-utilities","accountId":"acc-main","transactionDate":"2026-10-03T09:00:00Z","eventId":"ev-trip"},
              {"id":"t4","type":"expense","amount":-75000,"description":"Coffee Shop","categoryId":"cat-coffee","accountId":"acc-main","transactionDate":"2026-10-03T08:00:00Z","isExcludedFromReports":true},
              {"id":"t5","type":"income","amount":1200000,"description":"Freelance Project","categoryId":"cat-freelance","accountId":"acc-main","transactionDate":"2026-10-02T09:00:00Z"},
              {"id":"t-loan-anna","type":"expense","amount":-500000,"description":"Loan to Anna","categoryId":"cat-loan","accountId":"acc-main","transactionDate":"2026-10-01T09:00:00Z","isExcludedFromReports":true},
              {"id":"t-collect-anna","type":"income","amount":200000,"description":"Anna repaid you","categoryId":"cat-loan-collection","accountId":"acc-main","transactionDate":"2026-10-02T10:00:00Z","isExcludedFromReports":true}
            ],
            "budgets": [{"id":"b1","seriesId":"s1","categoryId":null,"periodType":"monthly","periodStart":"2026-10-01T00:00:00Z","periodEnd":"2026-10-31T00:00:00Z","amount":8000000,"currency":"VND","carriedOver":0,"rollover":false,"isRepeating":true,"isActive":true}],
            "recurringTransactions": [],
            "events": [
              {"id":"ev-trip","name":"Autumn trip","startDate":"2026-10-01T00:00:00Z","endDate":"2026-10-09T00:00:00Z","isArchived":false,"icon":"\#u{1F342}"},
              {"id":"ev-summer","name":"Summer holiday","startDate":"2026-07-01T00:00:00Z","endDate":"2026-07-14T00:00:00Z","isArchived":true,"icon":"\#u{1F3D6}\#u{FE0F}"}
            ],
            "people": [
              {"id":"person-anna","name":"Anna"},
              {"id":"person-minh","name":"Minh"}
            ],
            "debtEntries": [
              {"id":"debt-anna-lent","personId":"person-anna","kind":"lent","amount":500000,"currency":"VND","entryDate":"2026-10-01T09:00:00Z","description":"Loan to Anna","transactionId":"t-loan-anna"},
              {"id":"debt-anna-collected","personId":"person-anna","kind":"collected","amount":200000,"currency":"VND","entryDate":"2026-10-02T10:00:00Z","description":"Anna repaid you","transactionId":"t-collect-anna"},
              {"id":"debt-minh-borrowed","personId":"person-minh","kind":"borrowed","amount":300000,"currency":"VND","entryDate":"2026-10-03T09:00:00Z","description":"Borrowed from Minh"}
            ],
            "userSettings": [{"id":"settings-demo","cashFlowMonths":3,"yearOverYearYears":2,"baseCurrency":"VND","defaultAccountId":null,"hiddenCategoryIds":[],"firstWeekday":0}]
          },
          "deleted": [],
          "cursor": 100,
          "hasMore": false
        }
        """#

    static let demoImportPreviewJSON = #"""
        {
          "previewToken": "demo-preview-token",
          "summary": {"rowsToImport": 120, "skipped": 2, "invalid": 1, "duplicates": 2, "firstDate": "2026-08-01", "lastDate": "2026-10-04",
                      "totals": [{"currency": "VND", "income": 42000000, "expense": -18350000}, {"currency": "THB", "income": 0, "expense": -12450.5}]},
          "wallets": [
            {"name": "Cash", "currency": "VND", "rowCount": 92, "net": 23650000, "defaultChoice": {"merge": "acc-main"}, "choice": {"merge": "acc-main"}, "warnings": []},
            {"name": "Bangkok trip", "currency": "THB", "rowCount": 30, "net": -12450.5, "defaultChoice": {"create": {}}, "choice": {"create": {}}, "warnings": []}
          ],
          "categories": [
            {"name": "Food & Dining", "type": "expense", "rowCount": 70, "matchId": "cat-food", "suggestedParentId": null, "defaultChoice": {"existing": "cat-food"}, "choice": {"existing": "cat-food"}},
            {"name": "Street food", "type": "expense", "rowCount": 25, "matchId": null, "suggestedParentId": "cat-food", "defaultChoice": {"create": {"parentId": "cat-food"}}, "choice": {"create": {"parentId": "cat-food"}}},
            {"name": "Other Income", "type": "income", "rowCount": 1, "matchId": null, "suggestedParentId": null, "defaultChoice": {"create": {"parentId": null}}, "choice": {"create": {"parentId": null}}}
          ],
          "events": [{"name": "Bangkok 2026", "rowCount": 30, "eventId": null}],
          "transfers": {
            "sameCurrencyPairs": 4, "fees": 1,
            "crossCurrencyPairs": [
              {"out": {"sourceId": "41", "date": "2026-09-01", "amount": -7000000, "currency": "VND", "wallet": "Cash", "category": "Transfer", "note": "Exchange"},
               "in": {"sourceId": "42", "date": "2026-09-01", "amount": 9520, "currency": "THB", "wallet": "Bangkok trip", "category": "Transfer", "note": "Exchange"},
               "impliedRate": 0.00136}
            ],
            "unpairedLegs": [
              {"row": {"sourceId": "77", "date": "2026-09-12", "amount": 500000, "currency": "VND", "wallet": "Cash", "category": "Transfer", "note": "From savings"}, "reason": "noMatch", "choice": "import"}
            ]
          },
          "duplicates": [
            {"row": {"sourceId": "12", "date": "2026-10-03", "amount": -75000, "currency": "VND", "wallet": "Cash", "category": "Coffee", "note": "Coffee Shop"},
             "pairRow": null, "existingId": "t4", "existing": {"date": "2026-10-03", "amount": -75000, "description": "Coffee Shop"}, "choice": "keepExisting"},
            {"row": {"sourceId": "13", "date": "2026-10-04", "amount": -450000, "currency": "VND", "wallet": "Cash", "category": "Food & Dining", "note": "Grocery Shopping"},
             "pairRow": null, "existingId": "t2", "existing": {"date": "2026-10-04", "amount": -450000, "description": "Grocery Shopping"}, "choice": "keepExisting"}
          ],
          "invalidRows": [{"sourceId": "99", "reason": "badDate"}],
          "warnings": [{"code": "amountRounded", "sourceId": "58", "wallet": null, "currency": null}]
        }
        """#

    static let demoImportResultJSON =
        #"{"accountsCreated":1,"categoriesCreated":2,"eventsCreated":1,"transactionsCreated":120,"transfersCreated":5,"skipped":2}"#

    static let demoReplies: [String: Reply] = [
        "auth/login": .json(#"{"access_token":"demo-token","refresh_token":"demo-refresh","expires_in":3600}"#),
        "users/me": .json(#"{"id":"demo-user","email":"demo@gerfin.app"}"#),
        "auth/logout": .json(#"{"message":"Logged out"}"#),
        "auth/register": .json(#"{"message":"If this email is not already registered, an account has been created."}"#),
        "auth/password/forgot": .json(#"{"message":"If an account exists for this email, we sent a code."}"#),
        "auth/password/reset": .json(#"{"message":"Password updated. Please log in."}"#),
        "sync/changes": .json(StubAPIClient.demoSyncJSON),
        "currencies/rates": .json("[]"),
        "POST imports/moneylover/preview": .json(StubAPIClient.demoImportPreviewJSON),
        "POST imports/moneylover/commit": .json(StubAPIClient.demoImportResultJSON),
    ]
}
