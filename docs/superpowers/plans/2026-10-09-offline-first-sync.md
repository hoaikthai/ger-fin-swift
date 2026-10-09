# Offline-First Store and Sync Engine Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Make the GerFin iOS app offline-first: SwiftData holds every synced row, local edits go through an outbox, a sync engine pushes and pulls against the API's `/sync/changes` contract, auth refreshes tokens silently, and the dashboard (plus a new spending card) is computed entirely from local data.

**Architecture:** One generic `EntityRecord` SwiftData model stores every synced row as its wire JSON. `ChangeWriter` applies a local edit and queues a `PendingChange` in one save; `SyncEngine` (main actor, one context) pushes queued changes through the existing REST endpoints, pulls the change feed, and settles pending balance effects. `AuthSession` (actor) supplies and refreshes bearer tokens for `LiveAPIClient`. The dashboard reads through `LocalReader` and computes figures with pure functions (`DashboardFigures`, `SpendingInsights`).

**Tech Stack:** Swift 6, SwiftUI, Observation, SwiftData, Swift Charts, Network (`NWPathMonitor`), Swift Testing, XCTest (UI). No third-party dependencies.

**Spec:** `docs/superpowers/specs/2026-10-07-offline-first-sync-design.md` (contract: `../ger_fin_api/docs/superpowers/specs/2026-10-07-sync-and-refresh-tokens-design.md`)

## Global Constraints

- iOS 26.0+, iPhone only, Swift 6 language mode, no third-party dependencies.
- File-system synchronized folders: new files under `GerFin/`, `GerFinTests/`, `GerFinUITests/` are picked up automatically — never edit `project.pbxproj`.
- One primary type per file, named after the type (small private helpers may share a file).
- All user-facing text uses keys in `GerFin/Resources/Localizable.xcstrings` (`common.*`, `auth.*`, `dashboard.*`, `errors.*`, `validation.*`, new `sync.*`, `dashboard.spending.*`). No literal UI strings.
- Every error from `APIClient.send` is an `APIError`; show `error.userMessage`.
- Ids generated on the device are **lowercase** UUID strings (`UUID().uuidString.lowercased()`); the API's `uuid` validator rejects uppercase.
- `clientModifiedAt` is sent on every create/update; dates are encoded ISO 8601 (`JSONCoding.makeEncoder()`).
- Only active accounts count toward net worth; transfer legs (`relatedTransactionId != nil`) are excluded from cash flow, budgets and spending; conversion is `amount / rate[from] × rate[to]` with USD-based rates.
- Never swallow errors with `try?` except where a step explicitly says the call is best effort (logout's server call, the 5-minute timer's sleep).
- TDD: write the failing test first. Unit tests use Swift Testing with an in-memory `LocalStore`.
- Test commands (an iOS 26+ simulator named `iPhone 17` exists on this machine):
  - one suite: `xcodebuild test -project GerFin.xcodeproj -scheme GerFin -destination 'platform=iOS Simulator,name=iPhone 17' -only-testing:GerFinTests/<Suite> -quiet`
  - all unit tests: same with `-only-testing:GerFinTests`
  - build: `xcodebuild build -project GerFin.xcodeproj -scheme GerFin -destination 'platform=iOS Simulator,name=iPhone 17' -quiet`
  - UI tests (slow; run in the last task): `-only-testing:GerFinUITests`
- Baseline before this plan: all 84 `GerFinTests` pass; `LoginFlowTests` failed once on a simulator diagnostics timeout (environmental) — rerun before treating a UI failure as real.
- Commits: Conventional Commits (`type(scope): subject`, ≤ 72 chars). The user's global rule is "do not commit"; run the commit steps only if the user authorized commits for this execution, otherwise leave changes staged.

## Review Focus

1. **Uppercase ids rejected by the API** → every id the app generates must be lowercase. Test: Task 4 `generatedIdsAreLowercase`.
2. **Editing a transaction while its create is in flight** → the edit must survive (queued as a separate update, not merged into the sent create, not overwritten by the push reply). Test: Task 8 `editDuringInFlightCreateIsKept`.
3. **App killed after a change was marked sent but before the reply** → on the next run the change is re-sent (the server replays it safely) and a later edit is not merged into it. Tests: Task 3 `updateAfterSentCreateIsSeparate`, Task 8 `resendsChangeWithPriorAttempts`.
4. **Pull fails half way through the feed** → the cursor stays at the last fully applied page, nothing is lost, and the next run continues. Test: Task 9 `failedPageKeepsCursorOfLastAppliedPage`.
5. **Server deleted an account whose transactions remain** → the dashboard still renders; those transactions are excluded from currency-dependent totals and the figure is marked approximate. Test: Task 10 `transactionOnUnknownAccountMakesCashFlowApproximate`.

---
### Task 1: Wire types and endpoints

**Files:**
- Create: `GerFin/Core/Sync/JSONValue.swift`
- Create: `GerFin/Core/Sync/SyncEntity.swift`
- Create: `GerFin/Core/Sync/SyncDTOs.swift`
- Create: `GerFin/Core/Sync/SyncChanges.swift`
- Modify: `GerFin/Core/Network/Endpoint.swift` (add `patch`, `delete`)
- Modify: `GerFin/Core/Network/Endpoints.swift` (add sync/auth endpoints)
- Modify: `GerFin/Shared/Models/AuthModels.swift` (`LoginResponse` fields, `RefreshRequest`, `UserProfile`)
- Modify: `GerFin/Shared/Models/TransactionModels.swift` (`TransactionType` becomes `Codable`)
- Test: `GerFinTests/SyncDTOsTests.swift`, `GerFinTests/EndpointsTests.swift`

**Interfaces:**
- Produces:
  - `enum JSONValue: Codable, Equatable, Sendable` — cases `null, bool, number, string, array, object`; `subscript(key: String) -> JSONValue?`; `func merging(_ other: JSONValue) -> JSONValue`; `static func date(_ date: Date) -> JSONValue`; `static func encoded(_ value: some Encodable) throws -> JSONValue`; `func decoded<T: Decodable>(as: T.Type) throws -> T`; `func data() throws -> Data`; `static func decode(from data: Data) throws -> JSONValue`.
  - `enum SyncEntity: String, CaseIterable, Codable, Sendable` — `account, category, transaction, budget, recurringTransaction, userSettings`; `var path: String`; `var dtoType: any SyncDTO.Type`; `func storedRow(from value: JSONValue) throws -> StoredRow`.
  - `enum ChangeTarget: String, Codable, Sendable` — the six entity cases plus `transfer`; `init(_ entity: SyncEntity)`; `var entity: SyncEntity`.
  - `protocol SyncDTO: Codable, Equatable, Sendable` — `static var entity: SyncEntity`, `var id: String`, `var clientModifiedAt: Date? { get set }`, `var indexDate: Date` (default `.distantPast`).
  - DTOs: `AccountDTO`, `CategoryDTO`, `TransactionDTO` (`isTransferLeg`), `BudgetDTO`, `RecurringTransactionDTO`, `UserSettingsDTO`, `ExchangeRateDTO`.
  - `struct StoredRow: Equatable, Sendable { id: String; json: Data; date: Date }` with `init(_ row: some SyncDTO) throws`.
  - `struct SyncChanges: Decodable, Sendable` (`changes`, `deleted`, `cursor: Int64`, `hasMore`) with `func storedRows() throws -> [(SyncEntity, StoredRow)]`.
  - `Endpoints.refresh(token:)`, `Endpoints.logout(refreshToken:)`, `Endpoints.me()`, `Endpoints.syncChanges(cursor:limit:)`, `Endpoints.exchangeRates()`, `Endpoints.push(_:_:body:) -> Endpoint<JSONValue>`.
  - `LoginResponse(accessToken:refreshToken:expiresIn:)` with optional `refreshToken: String?`, `expiresIn: Int?`; `RefreshRequest`; `UserProfile { id, email }`.

- [ ] **Step 1: Write the failing tests**

`GerFinTests/SyncDTOsTests.swift`:

```swift
import Foundation
import Testing
@testable import GerFin

struct SyncDTOsTests {
    /// Shaped like `GET /sync/changes` from the Go API (raw model rows; `clientModifiedAt` omitted when null).
    static let feedJSON = #"""
    {
      "changes": {
        "accounts": [{"id":"a1","createdAt":"2026-10-01T00:00:00Z","updatedAt":"2026-10-01T00:00:00Z","seq":11,
                      "name":"Wallet","currency":"VND","balance":1500000,"isActive":true,"userId":"u1"}],
        "categories": [{"id":"c1","createdAt":"2026-10-01T00:00:00Z","updatedAt":"2026-10-01T00:00:00Z","seq":3,
                        "name":"Food","type":"expense","isDefault":true,"userId":null,"parentId":null}],
        "transactions": [{"id":"t1","createdAt":"2026-10-02T00:00:00Z","updatedAt":"2026-10-02T00:00:00Z","seq":12,
                          "clientModifiedAt":"2026-10-02T08:00:00.123456Z","type":"expense","amount":-45000,
                          "description":"Lunch","categoryId":"c1","userId":"u1","accountId":"a1",
                          "transactionDate":"2026-10-02T07:30:00Z"}],
        "budgets": [{"id":"b1","createdAt":"2026-10-01T00:00:00Z","updatedAt":"2026-10-01T00:00:00Z","seq":5,
                     "seriesId":"s1","categoryId":null,"userId":"u1","periodType":"monthly",
                     "periodStart":"2026-10-01T00:00:00Z","periodEnd":"2026-10-31T00:00:00Z","amount":8000000,
                     "currency":"VND","carriedOver":0,"rollover":false,"isActive":true}],
        "recurringTransactions": [],
        "userSettings": [{"id":"s1","createdAt":"2026-10-01T00:00:00Z","updatedAt":"2026-10-01T00:00:00Z","seq":2,
                          "userId":"u1","cashFlowMonths":3,"yearOverYearYears":2,"baseCurrency":"VND","defaultAccountId":null}]
      },
      "deleted": [{"entity":"transaction","id":"t0"}],
      "cursor": 12,
      "hasMore": false
    }
    """#

    @Test func decodesFeedPage() throws {
        let page = try JSONCoding.makeDecoder().decode(SyncChanges.self, from: Data(Self.feedJSON.utf8))

        #expect(page.cursor == 12)
        #expect(page.hasMore == false)
        #expect(page.deleted == [SyncChanges.Deleted(entity: "transaction", id: "t0")])
        #expect(page.changes.accounts.first?.balance == 1_500_000)
        #expect(page.changes.categories.first?.userId == nil)
        let tx = try #require(page.changes.transactions.first)
        #expect(tx.amount == -45_000)
        #expect(tx.relatedTransactionId == nil)
        #expect(tx.clientModifiedAt != nil)
        #expect(page.changes.budgets.first?.categoryId == nil)
        #expect(page.changes.userSettings.first?.baseCurrency == "VND")
        #expect(page.changes.accounts.first?.clientModifiedAt == nil)
    }

    @Test func storedRowsKeepEntityIdAndTransactionDate() throws {
        let page = try JSONCoding.makeDecoder().decode(SyncChanges.self, from: Data(Self.feedJSON.utf8))
        let rows = try page.storedRows()

        #expect(rows.map { $0.0 } == [.account, .category, .transaction, .budget, .userSettings])
        let tx = try #require(rows.first { $0.0 == .transaction }?.1)
        #expect(tx.id == "t1")
        #expect(tx.date == JSONCoding.parseDate("2026-10-02T07:30:00Z"))
        #expect(rows.first { $0.0 == .account }?.1.date == .distantPast)
    }

    @Test func storedRowFromPushReplyIgnoresNestedObjects() throws {
        let reply = try JSONValue.decode(from: Data(#"""
        {"id":"t9","type":"income","amount":10,"description":"Gift","categoryId":"c2","accountId":"a1",
         "transactionDate":"2026-10-03T00:00:00Z","account":{"id":"a1","currency":"VND"},"baseAmount":10,"baseCurrency":"VND"}
        """#.utf8))

        let row = try SyncEntity.transaction.storedRow(from: reply)
        let decoded = try JSONCoding.makeDecoder().decode(TransactionDTO.self, from: row.json)

        #expect(row.id == "t9")
        #expect(decoded.type == .income)
        #expect(decoded.accountId == "a1")
    }

    @Test func nilOptionalsAreOmittedWhenEncoding() throws {
        let row = TransactionDTO(id: "t1", type: .expense, amount: -1, description: "x", categoryId: "c", accountId: "a",
                                 transactionDate: Date(timeIntervalSince1970: 0))
        let value = try JSONValue.encoded(row)
        #expect(value["relatedTransactionId"] == nil)
        #expect(value["clientModifiedAt"] == nil)
        #expect(value["id"] == .string("t1"))
    }

    @Test func jsonValueMergingReplacesKeys() {
        let base = JSONValue.object(["a": .number(1), "b": .string("x")])
        let merged = base.merging(.object(["b": .string("y"), "c": .bool(true)]))
        #expect(merged == .object(["a": .number(1), "b": .string("y"), "c": .bool(true)]))
    }

    @Test func jsonValueRoundTripsAndDecodesDates() throws {
        let date = Date(timeIntervalSince1970: 1_800_000_000)
        let value = JSONValue.object(["when": .date(date), "n": .null, "list": .array([.number(2)])])
        let restored = try JSONValue.decode(from: try value.data())
        #expect(restored == value)

        struct Holder: Decodable { let when: Date }
        #expect(try value.decoded(as: Holder.self).when == date)
    }

    @Test func changeTargetMapsToEntity() {
        #expect(ChangeTarget(.recurringTransaction) == .recurringTransaction)
        #expect(ChangeTarget.transfer.entity == .transaction)
        #expect(SyncEntity.recurringTransaction.path == "recurring-transactions")
        #expect(SyncEntity.userSettings.path == "users/settings")
    }
}
```

Append to `GerFinTests/EndpointsTests.swift` (inside the struct):

```swift
    @Test func syncAndAuthEndpoints() throws {
        let changes = Endpoints.syncChanges(cursor: 42)
        #expect(changes.method == .get)
        #expect(changes.path == "sync/changes")
        #expect(changes.queryItems == [URLQueryItem(name: "cursor", value: "42"), URLQueryItem(name: "limit", value: "500")])

        let refresh = Endpoints.refresh(token: "r1")
        #expect(refresh.method == .post)
        #expect(refresh.path == "auth/refresh")
        #expect(refresh.requiresAuth == false)
        #expect(try jsonBody(refresh.body) == ["refresh_token": "r1"])

        #expect(try jsonBody(Endpoints.logout(refreshToken: "r1").body) == ["refresh_token": "r1"])
        #expect(Endpoints.logout(refreshToken: nil).body == nil)
        #expect(Endpoints.logout(refreshToken: nil).requiresAuth)
        #expect(Endpoints.me().path == "users/me")
        #expect(Endpoints.exchangeRates().path == "currencies/rates")
    }

    @Test func pushEndpointCarriesMethodPathAndBody() throws {
        let endpoint = Endpoints.push(.patch, "transactions/t1", body: .object(["description": .string("Lunch")]))
        #expect(endpoint.method == .patch)
        #expect(endpoint.path == "transactions/t1")
        #expect(try jsonBody(endpoint.body) == ["description": "Lunch"])
        #expect(Endpoints.push(.delete, "accounts/a1", body: nil).body == nil)
    }
```

- [ ] **Step 2: Run to see them fail**

Run: `xcodebuild test -project GerFin.xcodeproj -scheme GerFin -destination 'platform=iOS Simulator,name=iPhone 17' -only-testing:GerFinTests/SyncDTOsTests -only-testing:GerFinTests/EndpointsTests -quiet`
Expected: build failure — `cannot find 'SyncChanges' in scope`, `type 'Endpoints' has no member 'syncChanges'`.

- [ ] **Step 3: Implement `JSONValue`**

`GerFin/Core/Sync/JSONValue.swift`:

```swift
import Foundation

/// Any JSON value. Outbox payloads and push replies stay JSON so one engine serves every entity.
enum JSONValue: Codable, Equatable, Sendable {
    case null
    case bool(Bool)
    case number(Double)
    case string(String)
    case array([JSONValue])
    case object([String: JSONValue])

    init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        if container.decodeNil() {
            self = .null
        } else if let value = try? container.decode(Bool.self) {
            self = .bool(value)
        } else if let value = try? container.decode(Double.self) {
            self = .number(value)
        } else if let value = try? container.decode(String.self) {
            self = .string(value)
        } else if let value = try? container.decode([JSONValue].self) {
            self = .array(value)
        } else {
            self = .object(try container.decode([String: JSONValue].self))
        }
    }

    func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .null: try container.encodeNil()
        case .bool(let value): try container.encode(value)
        case .number(let value): try container.encode(value)
        case .string(let value): try container.encode(value)
        case .array(let value): try container.encode(value)
        case .object(let value): try container.encode(value)
        }
    }

    subscript(key: String) -> JSONValue? {
        if case .object(let object) = self { object[key] } else { nil }
    }

    /// Keys of `other` replace keys of `self`; if either side is not an object, `other` wins.
    func merging(_ other: JSONValue) -> JSONValue {
        guard case .object(var base) = self, case .object(let extra) = other else { return other }
        base.merge(extra) { _, new in new }
        return .object(base)
    }

    /// ISO 8601, matching `JSONCoding.makeEncoder()`.
    static func date(_ date: Date) -> JSONValue {
        .string(date.formatted(.iso8601))
    }

    static func encoded(_ value: some Encodable) throws -> JSONValue {
        try decode(from: JSONCoding.makeEncoder().encode(value))
    }

    static func decode(from data: Data) throws -> JSONValue {
        try JSONCoding.makeDecoder().decode(JSONValue.self, from: data)
    }

    func decoded<T: Decodable>(as type: T.Type) throws -> T {
        try JSONCoding.makeDecoder().decode(T.self, from: data())
    }

    func data() throws -> Data {
        try JSONCoding.makeEncoder().encode(self)
    }
}
```

(The `try?` chain in `init(from:)` is type probing, not error swallowing: the final `decode` throws if nothing matches.)

- [ ] **Step 4: Implement `SyncEntity` and `ChangeTarget`**

`GerFin/Core/Sync/SyncEntity.swift`:

```swift
import Foundation

/// The tables mirrored from the API. Raw values match `deleted[].entity` in `GET /sync/changes`.
enum SyncEntity: String, CaseIterable, Codable, Sendable {
    case account, category, transaction, budget, recurringTransaction, userSettings

    /// REST collection used to push changes.
    var path: String {
        switch self {
        case .account: "accounts"
        case .category: "categories"
        case .transaction: "transactions"
        case .budget: "budgets"
        case .recurringTransaction: "recurring-transactions"
        case .userSettings: "users/settings"
        }
    }

    var dtoType: any SyncDTO.Type {
        switch self {
        case .account: AccountDTO.self
        case .category: CategoryDTO.self
        case .transaction: TransactionDTO.self
        case .budget: BudgetDTO.self
        case .recurringTransaction: RecurringTransactionDTO.self
        case .userSettings: UserSettingsDTO.self
        }
    }

    /// Decodes a row (a feed row or a push reply, which may carry extra fields) and re-encodes it canonically.
    func storedRow(from value: JSONValue) throws -> StoredRow {
        try Self.storedRow(from: value, as: dtoType)
    }

    private static func storedRow<Row: SyncDTO>(from value: JSONValue, as _: Row.Type) throws -> StoredRow {
        try StoredRow(value.decoded(as: Row.self))
    }
}

/// What a pending change is sent to: one entity, or a transfer (two transaction legs in one request).
enum ChangeTarget: String, Codable, Sendable {
    case account, category, transaction, budget, recurringTransaction, userSettings, transfer

    init(_ entity: SyncEntity) {
        switch entity {
        case .account: self = .account
        case .category: self = .category
        case .transaction: self = .transaction
        case .budget: self = .budget
        case .recurringTransaction: self = .recurringTransaction
        case .userSettings: self = .userSettings
        }
    }

    var entity: SyncEntity {
        switch self {
        case .account: .account
        case .category: .category
        case .transaction, .transfer: .transaction
        case .budget: .budget
        case .recurringTransaction: .recurringTransaction
        case .userSettings: .userSettings
        }
    }
}
```

- [ ] **Step 5: Implement the DTOs**

`GerFin/Shared/Models/TransactionModels.swift`: change `enum TransactionType: String, Decodable, Sendable` to `enum TransactionType: String, Codable, Sendable`.

`GerFin/Core/Sync/SyncDTOs.swift`:

```swift
import Foundation

/// A row of a synced table as the API sends it in `GET /sync/changes`: relations are ids,
/// with no nested objects or computed fields. A missing `clientModifiedAt` decodes as `nil`.
protocol SyncDTO: Codable, Equatable, Sendable {
    static var entity: SyncEntity { get }
    var id: String { get }
    var clientModifiedAt: Date? { get set }
    /// Stored in `EntityRecord.date` for range reads (transactions only).
    var indexDate: Date { get }
}

extension SyncDTO {
    var indexDate: Date { .distantPast }
}

struct AccountDTO: SyncDTO {
    static let entity = SyncEntity.account
    var id: String
    var name: String
    var currency: String
    var balance: Double
    var description: String? = nil
    var isActive: Bool = true
    var clientModifiedAt: Date? = nil
}

struct CategoryDTO: SyncDTO {
    static let entity = SyncEntity.category
    var id: String
    var name: String
    var type: String
    var isDefault: Bool = false
    var userId: String? = nil
    var parentId: String? = nil
    var clientModifiedAt: Date? = nil
}

struct TransactionDTO: SyncDTO {
    static let entity = SyncEntity.transaction
    var id: String
    var type: TransactionType
    /// Signed: income > 0, expense < 0, in the account's currency.
    var amount: Double
    var description: String
    var categoryId: String
    var accountId: String
    var transactionDate: Date
    var relatedTransactionId: String? = nil
    var recurringTransactionId: String? = nil
    var clientModifiedAt: Date? = nil

    var indexDate: Date { transactionDate }
    /// One side of a transfer; excluded from cash flow, budgets and spending.
    var isTransferLeg: Bool { relatedTransactionId != nil }
}

struct BudgetDTO: SyncDTO {
    static let entity = SyncEntity.budget
    var id: String
    var seriesId: String
    var categoryId: String? = nil
    var periodType: String
    var periodStart: Date
    var periodEnd: Date
    var amount: Double
    var currency: String
    var carriedOver: Double = 0
    var rollover: Bool = false
    var isActive: Bool = true
    var clientModifiedAt: Date? = nil
}

struct RecurringTransactionDTO: SyncDTO {
    static let entity = SyncEntity.recurringTransaction
    var id: String
    var type: TransactionType
    var amount: Double
    var description: String
    var categoryId: String
    var accountId: String
    var frequency: String
    var startDate: Date
    var endDate: Date? = nil
    var nextDueDate: Date? = nil
    var isActive: Bool = true
    var clientModifiedAt: Date? = nil
}

struct UserSettingsDTO: SyncDTO {
    static let entity = SyncEntity.userSettings
    var id: String
    var cashFlowMonths: Int = 3
    var yearOverYearYears: Int = 2
    var baseCurrency: String
    var defaultAccountId: String? = nil
    var clientModifiedAt: Date? = nil
}

/// `GET /currencies/rates` row; rates are USD-based (`baseCurrency == "USD"`).
struct ExchangeRateDTO: Decodable, Equatable, Sendable {
    let baseCurrency: String
    let targetCurrency: String
    let rate: Double
}

/// A row ready to store: id, canonical JSON, and the indexed date.
struct StoredRow: Equatable, Sendable {
    let id: String
    let json: Data
    let date: Date

    init(_ row: some SyncDTO) throws {
        id = row.id
        json = try JSONCoding.makeEncoder().encode(row)
        date = row.indexDate
    }
}
```

`GerFin/Core/Sync/SyncChanges.swift`:

```swift
import Foundation

/// One page of `GET /sync/changes`.
struct SyncChanges: Decodable, Sendable {
    struct Rows: Decodable, Sendable {
        var accounts: [AccountDTO]
        var categories: [CategoryDTO]
        var transactions: [TransactionDTO]
        var budgets: [BudgetDTO]
        var recurringTransactions: [RecurringTransactionDTO]
        var userSettings: [UserSettingsDTO]
    }

    struct Deleted: Decodable, Equatable, Sendable {
        let entity: String
        let id: String
    }

    let changes: Rows
    let deleted: [Deleted]
    let cursor: Int64
    let hasMore: Bool

    func storedRows() throws -> [(SyncEntity, StoredRow)] {
        var rows: [(SyncEntity, StoredRow)] = []
        func add(_ dtos: [some SyncDTO]) throws {
            for dto in dtos { rows.append((type(of: dto).entity, try StoredRow(dto))) }
        }
        try add(changes.accounts)
        try add(changes.categories)
        try add(changes.transactions)
        try add(changes.budgets)
        try add(changes.recurringTransactions)
        try add(changes.userSettings)
        return rows
    }
}
```

- [ ] **Step 6: Endpoints and auth models**

`GerFin/Core/Network/Endpoint.swift` — extend the enum:

```swift
enum HTTPMethod: String, Sendable {
    case get = "GET"
    case post = "POST"
    case patch = "PATCH"
    case delete = "DELETE"
}
```

`GerFin/Shared/Models/AuthModels.swift` — replace `LoginResponse` and add the new types:

```swift
/// Reply to login and refresh.
struct LoginResponse: Decodable, Equatable, Sendable {
    let accessToken: String
    let refreshToken: String?
    /// Access token lifetime in seconds.
    let expiresIn: Int?

    init(accessToken: String, refreshToken: String? = nil, expiresIn: Int? = nil) {
        self.accessToken = accessToken
        self.refreshToken = refreshToken
        self.expiresIn = expiresIn
    }

    private enum CodingKeys: String, CodingKey {
        case accessToken = "access_token"
        case refreshToken = "refresh_token"
        case expiresIn = "expires_in"
    }
}

struct RefreshRequest: Encodable, Sendable {
    let refreshToken: String

    private enum CodingKeys: String, CodingKey { case refreshToken = "refresh_token" }
}

/// `GET /users/me`; only the fields the app needs.
struct UserProfile: Decodable, Equatable, Sendable {
    let id: String
    let email: String
}
```

`GerFin/Core/Network/Endpoints.swift` — add inside `enum Endpoints` (keep the existing members for now; Task 12 removes the dashboard ones):

```swift
    static func refresh(token: String) -> Endpoint<LoginResponse> {
        Endpoint(method: .post, path: "auth/refresh", body: encode(RefreshRequest(refreshToken: token)), requiresAuth: false)
    }

    /// Sending the refresh token also ends that refresh session on the server.
    static func logout(refreshToken: String?) -> Endpoint<EmptyResponse> {
        Endpoint(method: .post, path: "auth/logout", body: refreshToken.flatMap { encode(RefreshRequest(refreshToken: $0)) })
    }

    static func me() -> Endpoint<UserProfile> {
        Endpoint(method: .get, path: "users/me")
    }

    static func syncChanges(cursor: Int64, limit: Int = 500) -> Endpoint<SyncChanges> {
        Endpoint(method: .get, path: "sync/changes", queryItems: [
            URLQueryItem(name: "cursor", value: String(cursor)),
            URLQueryItem(name: "limit", value: String(limit)),
        ])
    }

    static func exchangeRates() -> Endpoint<[ExchangeRateDTO]> {
        Endpoint(method: .get, path: "currencies/rates")
    }

    /// A queued change sent to its REST endpoint; the reply is kept as JSON.
    static func push(_ method: HTTPMethod, _ path: String, body: JSONValue?) -> Endpoint<JSONValue> {
        Endpoint(method: method, path: path, body: body.flatMap { try? $0.data() })
    }
```

(`try?` here mirrors the existing `encode(_:)` helper: encoding a `JSONValue` cannot fail.)

- [ ] **Step 7: Run the tests**

Run: `xcodebuild test -project GerFin.xcodeproj -scheme GerFin -destination 'platform=iOS Simulator,name=iPhone 17' -only-testing:GerFinTests -quiet`
Expected: PASS — the new suites and every existing suite (`ModelDecodingTests.decodesLoginResponse` still passes because `LoginResponse(accessToken:)` keeps defaults).

- [ ] **Step 8: Commit**

```bash
git add GerFin/Core/Sync GerFin/Core/Network GerFin/Shared/Models GerFinTests/SyncDTOsTests.swift GerFinTests/EndpointsTests.swift
git commit -m "feat(sync): add wire types and sync endpoints"
```

---
### Task 2: Local store

**Files:**
- Create: `GerFin/Core/Persistence/EntityRecord.swift`
- Create: `GerFin/Core/Persistence/PendingChange.swift`
- Create: `GerFin/Core/Persistence/SyncState.swift`
- Create: `GerFin/Core/Persistence/LocalStore.swift`
- Create: `GerFinTests/Support/SyncFixtures.swift`
- Test: `GerFinTests/LocalStoreTests.swift`

**Interfaces:**
- Consumes: `SyncEntity`, `ChangeTarget`, `StoredRow`, `SyncDTO`, `JSONValue` (Task 1).
- Produces:
  - `@Model final class EntityRecord` — `table: String`, `rowId: String`, `json: Data`, `serverJSON: Data?`, `date: Date`, `deletedLocally: Bool`, `balancePending: Bool`, `balanceBase: Data?`, `confirmedAt: Date?`; `init(table: SyncEntity, stored: StoredRow, confirmed: Bool)`; `var entity: SyncEntity`; `func apply(_ row: StoredRow)`; `func markBalancePending(base: Data?)`; `func decoded<Row: SyncDTO>(_: Row.Type) throws -> Row`.
  - `enum ChangeKind: String { create, update, delete }`, `enum ChangeStatus: String { queued, failed }`.
  - `@Model final class PendingChange` — `seq: Int64`, `target: String`, `rowId: String`, `kind: String`, `payload: Data`, `attempts: Int`, `lastError: String?`, `status: String`, `createdAt: Date`; `init(seq:target:rowId:kind:payload:createdAt:)` (`payload: JSONValue`, throws); `changeTarget`, `changeKind`, `changeStatus { get set }`, `isUnsent`, `rowIds: [String]`, `func payloadValue() throws -> JSONValue`, `func setPayload(_: JSONValue) throws`.
  - `@Model final class SyncState` — `cursor: Int64`, `lastSyncedAt: Date?`, `ownerUserId: String?`, `ratesJSON: Data?`, `nextChangeSeq: Int64`.
  - `@MainActor @Observable final class LocalStore` — `init(inMemory: Bool) throws`; `revision: Int`; `context: ModelContext`; `state() throws -> SyncState`; `record(_:id:) throws -> EntityRecord?`; `records(_:includeDeleted:) throws -> [EntityRecord]`; `transactionRecords(from:to:) throws -> [EntityRecord]` (newest first); `latestTransactionRecords(limit:) throws -> [EntityRecord]`; `changes() throws -> [PendingChange]`; `changes(status:) throws`; `change(seq:) throws -> PendingChange?`; `changes(forRow:) throws -> [PendingChange]`; `hasChanges(forRow:) throws -> Bool`; `nextChangeSeq() throws -> Int64`; `rates() throws -> [String: Double]`; `setRates(_:) throws`; `save() throws` (bumps `revision`); `wipe() throws`.
  - Test support `Fixtures` (see Step 1).

- [ ] **Step 1: Test fixtures**

`GerFinTests/Support/SyncFixtures.swift`:

```swift
import Foundation
@testable import GerFin

/// Builders for synced rows and an in-memory store. Dates default to October 2026.
@MainActor
enum Fixtures {
    static func store() throws -> LocalStore { try LocalStore(inMemory: true) }

    static func date(_ iso: String) -> Date {
        JSONCoding.parseDate(iso)!
    }

    static func account(_ id: String = "acc-1", currency: String = "VND", balance: Double = 1_000_000,
                        isActive: Bool = true) -> AccountDTO {
        AccountDTO(id: id, name: "Account \(id)", currency: currency, balance: balance, isActive: isActive)
    }

    static func category(_ id: String = "cat-1", name: String = "Food", type: String = "expense",
                         isDefault: Bool = false, parentId: String? = nil) -> CategoryDTO {
        CategoryDTO(id: id, name: name, type: type, isDefault: isDefault, parentId: parentId)
    }

    static func transaction(_ id: String = "tx-1", amount: Double = -50_000, type: TransactionType? = nil,
                            account: String = "acc-1", category: String = "cat-1",
                            date: String = "2026-10-05T09:00:00Z", relatedId: String? = nil,
                            description: String = "Lunch") -> TransactionDTO {
        TransactionDTO(id: id, type: type ?? (amount < 0 ? .expense : .income), amount: amount, description: description,
                       categoryId: category, accountId: account, transactionDate: self.date(date),
                       relatedTransactionId: relatedId)
    }

    static func budget(_ id: String = "bud-1", amount: Double = 5_000_000, currency: String = "VND",
                       start: String = "2026-10-01T00:00:00Z", end: String = "2026-10-31T00:00:00Z",
                       carriedOver: Double = 0, categoryId: String? = nil) -> BudgetDTO {
        BudgetDTO(id: id, seriesId: "series-\(id)", categoryId: categoryId, periodType: "monthly",
                  periodStart: date(start), periodEnd: date(end), amount: amount, currency: currency,
                  carriedOver: carriedOver)
    }

    static func settings(baseCurrency: String = "VND") -> UserSettingsDTO {
        UserSettingsDTO(id: "settings-1", baseCurrency: baseCurrency)
    }

    /// Inserts rows as already-synced server records.
    static func seed(_ store: LocalStore, _ rows: [any SyncDTO]) throws {
        for row in rows {
            store.context.insert(EntityRecord(table: type(of: row).entity, stored: try StoredRow(row), confirmed: true))
        }
        try store.save()
    }
}
```

- [ ] **Step 2: Write the failing tests**

`GerFinTests/LocalStoreTests.swift`:

```swift
import Foundation
import Testing
@testable import GerFin

@MainActor
struct LocalStoreTests {
    @Test func savesAndFindsRecordsByTableAndId() throws {
        let store = try Fixtures.store()
        try Fixtures.seed(store, [Fixtures.account("a1"), Fixtures.transaction("t1"), Fixtures.category("a1")])

        let account = try #require(try store.record(.account, id: "a1"))
        #expect(account.entity == .account)
        #expect(try account.decoded(AccountDTO.self).id == "a1")
        #expect(account.serverJSON == account.json)
        #expect(try store.record(.category, id: "a1") != nil)
        #expect(try store.record(.account, id: "missing") == nil)
        #expect(try store.records(.transaction).count == 1)
    }

    @Test func recordsExcludeLocallyDeletedUnlessAsked() throws {
        let store = try Fixtures.store()
        try Fixtures.seed(store, [Fixtures.account("a1"), Fixtures.account("a2")])
        try #require(try store.record(.account, id: "a2")).deletedLocally = true
        try store.save()

        #expect(try store.records(.account).map(\.rowId) == ["a1"])
        #expect(try store.records(.account, includeDeleted: true).count == 2)
    }

    @Test func transactionRangeIsHalfOpenAndNewestFirst() throws {
        let store = try Fixtures.store()
        try Fixtures.seed(store, [
            Fixtures.transaction("sep", date: "2026-09-30T23:59:59Z"),
            Fixtures.transaction("oct1", date: "2026-10-01T00:00:00Z"),
            Fixtures.transaction("oct9", date: "2026-10-09T10:00:00Z"),
            Fixtures.transaction("nov", date: "2026-11-01T00:00:00Z"),
        ])

        let ids = try store.transactionRecords(from: Fixtures.date("2026-10-01T00:00:00Z"),
                                               to: Fixtures.date("2026-11-01T00:00:00Z")).map(\.rowId)
        #expect(ids == ["oct9", "oct1"])
        #expect(try store.latestTransactionRecords(limit: 2).map(\.rowId) == ["nov", "oct9"])
    }

    @Test func changeSequenceIncrementsAndChangesSortBySeq() throws {
        let store = try Fixtures.store()
        let first = try store.nextChangeSeq()
        let second = try store.nextChangeSeq()
        #expect(second == first + 1)

        store.context.insert(try PendingChange(seq: second, target: .transaction, rowId: "t1", kind: .update,
                                               payload: .object([:]), createdAt: .now))
        store.context.insert(try PendingChange(seq: first, target: .transaction, rowId: "t1", kind: .create,
                                               payload: .object(["id": .string("t1")]), createdAt: .now))
        try store.save()

        #expect(try store.changes().map(\.seq) == [first, second])
        #expect(try store.changes(forRow: "t1").first?.changeKind == .create)
        #expect(try store.hasChanges(forRow: "t1"))
        #expect(try store.hasChanges(forRow: "t2") == false)
        #expect(try store.change(seq: second)?.changeKind == .update)
    }

    @Test func transferChangeCoversBothLegs() throws {
        let store = try Fixtures.store()
        store.context.insert(try PendingChange(seq: 1, target: .transfer, rowId: "src", kind: .create,
                                               payload: .object(["id": .string("src"), "relatedId": .string("dst")]),
                                               createdAt: .now))
        try store.save()

        #expect(try store.changes(forRow: "dst").count == 1)
        #expect(try store.changes().first?.rowIds == ["src", "dst"])
    }

    @Test func pendingChangeStateHelpers() throws {
        let change = try PendingChange(seq: 1, target: .account, rowId: "a1", kind: .update,
                                       payload: .object(["name": .string("x")]), createdAt: .now)
        #expect(change.isUnsent)
        #expect(change.changeStatus == .queued)
        change.attempts = 1
        #expect(change.isUnsent == false)
        change.changeStatus = .failed
        #expect(change.status == "failed")
        try change.setPayload(.object(["name": .string("y")]))
        #expect(try change.payloadValue()["name"] == .string("y"))
    }

    @Test func ratesRoundTrip() throws {
        let store = try Fixtures.store()
        #expect(try store.rates().isEmpty)
        try store.setRates(["VND": 25_000, "EUR": 0.9])
        try store.save()
        #expect(try store.rates() == ["VND": 25_000, "EUR": 0.9])
    }

    @Test func saveBumpsRevisionAndWipeClearsEverything() throws {
        let store = try Fixtures.store()
        let before = store.revision
        try Fixtures.seed(store, [Fixtures.account("a1")])
        #expect(store.revision > before)
        try store.state().ownerUserId = "u1"
        store.context.insert(try PendingChange(seq: 1, target: .account, rowId: "a1", kind: .update,
                                               payload: .object([:]), createdAt: .now))
        try store.save()

        try store.wipe()

        #expect(try store.records(.account, includeDeleted: true).isEmpty)
        #expect(try store.changes().isEmpty)
        #expect(try store.state().ownerUserId == nil)
        #expect(try store.state().cursor == 0)
    }
}
```

- [ ] **Step 3: Run to see them fail**

Run: `xcodebuild test … -only-testing:GerFinTests/LocalStoreTests -quiet` (full destination flags as in Global Constraints)
Expected: build failure — `cannot find 'LocalStore' in scope`.

- [ ] **Step 4: Implement the models**

`GerFin/Core/Persistence/EntityRecord.swift`:

```swift
import Foundation
import SwiftData

/// One row of any synced table (see `SyncEntity`), stored as the entity's wire JSON.
@Model
final class EntityRecord {
    #Unique<EntityRecord>([\.table, \.rowId])
    #Index<EntityRecord>([\.table], [\.table, \.date])

    /// `SyncEntity` raw value.
    var table: String
    var rowId: String
    /// Current local version (may include unsynced edits).
    var json: Data
    /// Last server-confirmed version; `nil` if the server has never confirmed this row.
    var serverJSON: Data?
    /// `transactionDate` for transactions, `.distantPast` otherwise.
    var date: Date
    /// Deleted on this device, awaiting server confirmation; hidden from every read.
    var deletedLocally: Bool
    /// Transactions only: a local change not yet reflected in the pulled account balances.
    var balancePending: Bool
    /// The version reflected in the pulled balances when `balancePending` was set (`nil` for a new row).
    var balanceBase: Data?
    /// When the server last confirmed a push of this row.
    var confirmedAt: Date?

    init(table: SyncEntity, stored: StoredRow, confirmed: Bool) {
        self.table = table.rawValue
        rowId = stored.id
        json = stored.json
        serverJSON = confirmed ? stored.json : nil
        date = stored.date
        deletedLocally = false
        balancePending = false
        balanceBase = nil
        confirmedAt = nil
    }

    var entity: SyncEntity { SyncEntity(rawValue: table) ?? .transaction }

    func apply(_ row: StoredRow) {
        json = row.json
        date = row.date
    }

    /// Records the pre-change version once; later edits keep the first base.
    func markBalancePending(base: Data?) {
        guard !balancePending else { return }
        balancePending = true
        balanceBase = base
    }

    func decoded<Row: SyncDTO>(_ type: Row.Type) throws -> Row {
        try JSONCoding.makeDecoder().decode(Row.self, from: json)
    }
}
```

`GerFin/Core/Persistence/PendingChange.swift`:

```swift
import Foundation
import SwiftData

enum ChangeKind: String, Sendable {
    case create, update, delete
}

enum ChangeStatus: String, Sendable {
    case queued, failed
}

/// One queued local edit, replayed to the API in `seq` order.
@Model
final class PendingChange {
    var seq: Int64
    /// `ChangeTarget` raw value.
    var target: String
    var rowId: String
    /// `ChangeKind` raw value.
    var kind: String
    /// Request body (JSON object); for updates only the changed fields.
    var payload: Data
    /// Incremented before each send; `0` means the server has never seen it.
    var attempts: Int
    var lastError: String?
    /// `ChangeStatus` raw value.
    var status: String
    var createdAt: Date

    init(seq: Int64, target: ChangeTarget, rowId: String, kind: ChangeKind, payload: JSONValue, createdAt: Date) throws {
        self.seq = seq
        self.target = target.rawValue
        self.rowId = rowId
        self.kind = kind.rawValue
        self.payload = try payload.data()
        attempts = 0
        lastError = nil
        status = ChangeStatus.queued.rawValue
        self.createdAt = createdAt
    }

    var changeTarget: ChangeTarget { ChangeTarget(rawValue: target) ?? .transaction }
    var changeKind: ChangeKind { ChangeKind(rawValue: kind) ?? .update }

    var changeStatus: ChangeStatus {
        get { ChangeStatus(rawValue: status) ?? .queued }
        set { status = newValue.rawValue }
    }

    /// Queued and never sent: later edits may still be merged into it.
    var isUnsent: Bool { attempts == 0 && changeStatus == .queued }

    /// Rows this change touches: both legs for a transfer.
    var rowIds: [String] {
        guard changeTarget == .transfer, case .string(let related)? = (try? payloadValue())?["relatedId"] else {
            return [rowId]
        }
        return [rowId, related]
    }

    func payloadValue() throws -> JSONValue {
        try JSONValue.decode(from: payload)
    }

    func setPayload(_ value: JSONValue) throws {
        payload = try value.data()
    }
}
```

(`rowIds` reads a payload this app wrote itself; a payload that cannot be decoded simply has no related leg.)

`GerFin/Core/Persistence/SyncState.swift`:

```swift
import Foundation
import SwiftData

/// Single-row sync bookkeeping.
@Model
final class SyncState {
    var cursor: Int64
    var lastSyncedAt: Date?
    var ownerUserId: String?
    /// USD-based rates as `[currency: rate]` JSON.
    var ratesJSON: Data?
    var nextChangeSeq: Int64

    init() {
        cursor = 0
        lastSyncedAt = nil
        ownerUserId = nil
        ratesJSON = nil
        nextChangeSeq = 1
    }
}
```

- [ ] **Step 5: Implement `LocalStore`**

`GerFin/Core/Persistence/LocalStore.swift`:

```swift
import Foundation
import Observation
import SwiftData

/// The app's SwiftData store. Everything runs on the main actor with one context, so the
/// writer and the sync engine never race on stale copies of the same row.
@MainActor
@Observable
final class LocalStore {
    /// Increments after every save, so views can recompute derived data.
    private(set) var revision = 0

    @ObservationIgnored private let container: ModelContainer
    var context: ModelContext { container.mainContext }

    init(inMemory: Bool) throws {
        let schema = Schema([EntityRecord.self, PendingChange.self, SyncState.self])
        let configuration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: inMemory)
        container = try ModelContainer(for: schema, configurations: configuration)
    }

    func state() throws -> SyncState {
        if let existing = try context.fetch(FetchDescriptor<SyncState>()).first { return existing }
        let created = SyncState()
        context.insert(created)
        return created
    }

    func record(_ table: SyncEntity, id: String) throws -> EntityRecord? {
        let name = table.rawValue
        var descriptor = FetchDescriptor<EntityRecord>(predicate: #Predicate { $0.table == name && $0.rowId == id })
        descriptor.fetchLimit = 1
        return try context.fetch(descriptor).first
    }

    func records(_ table: SyncEntity, includeDeleted: Bool = false) throws -> [EntityRecord] {
        let name = table.rawValue
        let predicate = includeDeleted
            ? #Predicate<EntityRecord> { $0.table == name }
            : #Predicate<EntityRecord> { $0.table == name && $0.deletedLocally == false }
        return try context.fetch(FetchDescriptor(predicate: predicate, sortBy: [SortDescriptor(\.rowId)]))
    }

    /// Live transactions with `start <= date < end`, newest first.
    func transactionRecords(from start: Date, to end: Date) throws -> [EntityRecord] {
        let name = SyncEntity.transaction.rawValue
        let descriptor = FetchDescriptor<EntityRecord>(
            predicate: #Predicate { $0.table == name && $0.deletedLocally == false && $0.date >= start && $0.date < end },
            sortBy: [SortDescriptor(\.date, order: .reverse)]
        )
        return try context.fetch(descriptor)
    }

    func latestTransactionRecords(limit: Int) throws -> [EntityRecord] {
        let name = SyncEntity.transaction.rawValue
        var descriptor = FetchDescriptor<EntityRecord>(
            predicate: #Predicate { $0.table == name && $0.deletedLocally == false },
            sortBy: [SortDescriptor(\.date, order: .reverse)]
        )
        descriptor.fetchLimit = limit
        return try context.fetch(descriptor)
    }

    func changes() throws -> [PendingChange] {
        try context.fetch(FetchDescriptor<PendingChange>(sortBy: [SortDescriptor(\.seq)]))
    }

    func changes(status: ChangeStatus) throws -> [PendingChange] {
        let raw = status.rawValue
        return try context.fetch(FetchDescriptor<PendingChange>(predicate: #Predicate { $0.status == raw },
                                                                sortBy: [SortDescriptor(\.seq)]))
    }

    func change(seq: Int64) throws -> PendingChange? {
        var descriptor = FetchDescriptor<PendingChange>(predicate: #Predicate { $0.seq == seq })
        descriptor.fetchLimit = 1
        return try context.fetch(descriptor).first
    }

    /// Changes touching a row, oldest first (a transfer change touches both legs).
    func changes(forRow id: String) throws -> [PendingChange] {
        try changes().filter { $0.rowIds.contains(id) }
    }

    func hasChanges(forRow id: String) throws -> Bool {
        try !changes(forRow: id).isEmpty
    }

    func nextChangeSeq() throws -> Int64 {
        let state = try state()
        let seq = state.nextChangeSeq
        state.nextChangeSeq += 1
        return seq
    }

    func rates() throws -> [String: Double] {
        guard let data = try state().ratesJSON else { return [:] }
        return try JSONDecoder().decode([String: Double].self, from: data)
    }

    func setRates(_ rates: [String: Double]) throws {
        try state().ratesJSON = try JSONEncoder().encode(rates)
    }

    func save() throws {
        try context.save()
        revision += 1
    }

    /// Deletes every synced row, queued change and sync bookmark (log out / different user).
    func wipe() throws {
        try context.delete(model: EntityRecord.self)
        try context.delete(model: PendingChange.self)
        try context.delete(model: SyncState.self)
        try save()
    }
}
```

- [ ] **Step 6: Run the tests**

Run: `xcodebuild test … -only-testing:GerFinTests/LocalStoreTests -quiet`
Expected: PASS (8 tests). If `#Unique`/`#Index` fail to compile on this SDK, report it (do not drop them silently).

- [ ] **Step 7: Commit**

```bash
git add GerFin/Core/Persistence GerFinTests/Support/SyncFixtures.swift GerFinTests/LocalStoreTests.swift
git commit -m "feat(sync): add SwiftData local store"
```

---
### Task 3: Change writer (outbox)

**Files:**
- Create: `GerFin/Core/Sync/ChangeWriter.swift`
- Test: `GerFinTests/ChangeWriterTests.swift`

**Interfaces:**
- Consumes: `LocalStore`, `EntityRecord`, `PendingChange`, `SyncDTO`, `TransactionDTO`, `JSONValue` (Tasks 1–2).
- Produces: `@MainActor final class ChangeWriter` —
  - `init(store: LocalStore, now: @escaping () -> Date = Date.init)`; `var onWrite: () -> Void` (called after every successful write).
  - `func create<Row: SyncDTO>(_ row: Row, body: JSONValue) throws` — `body` is the create request body without `id`/`clientModifiedAt` (added here).
  - `func update<Row: SyncDTO>(_ row: Row, changes: JSONValue) throws` — `row` is the full new local version; `changes` only the edited fields. Throws `ChangeWriterError.notFound`.
  - `func delete(_ table: SyncEntity, id: String) throws` (no-op if already gone).
  - `func createTransfer(source: TransactionDTO, destination: TransactionDTO, body: JSONValue) throws`.
  - `func retry(seq: Int64) throws`, `func discard(seq: Int64) throws`.
  - `enum ChangeWriterError: Error, Equatable { case notFound }`.

- [ ] **Step 1: Write the failing tests**

`GerFinTests/ChangeWriterTests.swift`:

```swift
import Foundation
import Testing
@testable import GerFin

@MainActor
struct ChangeWriterTests {
    let store: LocalStore
    let writer: ChangeWriter
    let stamp: Date

    init() throws {
        let fixed = Fixtures.date("2026-10-09T10:00:00Z")
        stamp = fixed
        store = try Fixtures.store()
        writer = ChangeWriter(store: store, now: { fixed })
    }

    private func body(_ change: PendingChange?) throws -> JSONValue {
        try #require(change).payloadValue()
    }

    private func createLunch(id: String = "t1") throws -> TransactionDTO {
        let row = Fixtures.transaction(id)
        try writer.create(row, body: .object(["description": .string(row.description), "amount": .number(row.amount)]))
        return row
    }

    @Test func createSavesRecordAndQueuesCreateWithIdAndStamp() throws {
        var writes = 0
        writer.onWrite = { writes += 1 }

        _ = try createLunch()

        let record = try #require(try store.record(.transaction, id: "t1"))
        #expect(record.serverJSON == nil)
        #expect(record.balancePending)
        #expect(record.balanceBase == nil)
        #expect(try record.decoded(TransactionDTO.self).clientModifiedAt == stamp)
        let change = try #require(try store.changes().first)
        #expect(change.changeKind == .create)
        #expect(change.changeTarget == .transaction)
        #expect(try change.payloadValue()["id"] == .string("t1"))
        #expect(try change.payloadValue()["clientModifiedAt"] == .date(stamp))
        #expect(try change.payloadValue()["description"] == .string("Lunch"))
        #expect(writes == 1)
    }

    @Test func updateMergesIntoUnsentCreate() throws {
        var row = try createLunch()
        row.description = "Dinner"

        try writer.update(row, changes: .object(["description": .string("Dinner")]))

        let changes = try store.changes()
        #expect(changes.count == 1)
        #expect(try body(changes.first)["description"] == .string("Dinner"))
        #expect(try body(changes.first)["id"] == .string("t1"))
        #expect(try #require(try store.record(.transaction, id: "t1")).decoded(TransactionDTO.self).description == "Dinner")
    }

    @Test func updateAfterSentCreateIsSeparate() throws {
        var row = try createLunch()
        try #require(try store.changes().first).attempts = 1
        try store.save()
        row.description = "Dinner"

        try writer.update(row, changes: .object(["description": .string("Dinner")]))

        let changes = try store.changes()
        #expect(changes.map(\.changeKind) == [.create, .update])
        #expect(try body(changes.first)["description"] == .string("Lunch"))
        #expect(try body(changes.last)["description"] == .string("Dinner"))
    }

    @Test func consecutiveUnsentUpdatesMerge() throws {
        let synced = Fixtures.transaction("t1")
        try Fixtures.seed(store, [synced])
        var row = synced
        row.description = "A"
        try writer.update(row, changes: .object(["description": .string("A")]))
        row.amount = -1
        try writer.update(row, changes: .object(["amount": .number(-1)]))

        let changes = try store.changes()
        #expect(changes.count == 1)
        #expect(try body(changes.first) == .object(["description": .string("A"), "amount": .number(-1),
                                                    "clientModifiedAt": .date(stamp)]))
    }

    @Test func updateOfSyncedRecordCapturesBalanceBaseOnce() throws {
        let synced = Fixtures.transaction("t1")
        try Fixtures.seed(store, [synced])
        let original = try #require(try store.record(.transaction, id: "t1")).json
        var row = synced
        row.amount = -2
        try writer.update(row, changes: .object(["amount": .number(-2)]))
        row.amount = -3
        try writer.update(row, changes: .object(["amount": .number(-3)]))

        let record = try #require(try store.record(.transaction, id: "t1"))
        #expect(record.balancePending)
        #expect(record.balanceBase == original)
    }

    @Test func updateOfMissingRowThrows() throws {
        #expect(throws: ChangeWriterError.notFound) {
            try writer.update(Fixtures.transaction("nope"), changes: .object([:]))
        }
    }

    @Test func failedChangeIsNotMergedInto() throws {
        let synced = Fixtures.account("a1")
        try Fixtures.seed(store, [synced])
        var row = synced
        row.name = "A"
        try writer.update(row, changes: .object(["name": .string("A")]))
        try #require(try store.changes().first).changeStatus = .failed
        try store.save()
        row.name = "B"
        try writer.update(row, changes: .object(["name": .string("B")]))

        #expect(try store.changes().count == 2)
    }

    @Test func deletingUnsentCreateLeavesNothing() throws {
        _ = try createLunch()

        try writer.delete(.transaction, id: "t1")

        #expect(try store.record(.transaction, id: "t1") == nil)
        #expect(try store.changes().isEmpty)
    }

    @Test func deletingSentCreateQueuesDelete() throws {
        _ = try createLunch()
        try #require(try store.changes().first).attempts = 1
        try store.save()

        try writer.delete(.transaction, id: "t1")

        #expect(try store.changes().map(\.changeKind) == [.create, .delete])
        #expect(try #require(try store.record(.transaction, id: "t1")).deletedLocally)
        #expect(try store.records(.transaction).isEmpty)
    }

    @Test func deletingSyncedRecordDropsUnsentUpdatesAndQueuesDelete() throws {
        let synced = Fixtures.transaction("t1")
        try Fixtures.seed(store, [synced])
        var row = synced
        row.description = "edit"
        try writer.update(row, changes: .object(["description": .string("edit")]))

        try writer.delete(.transaction, id: "t1")

        let changes = try store.changes()
        #expect(changes.map(\.changeKind) == [.delete])
        #expect(try body(changes.first) == .object([:]))
        let record = try #require(try store.record(.transaction, id: "t1"))
        #expect(record.deletedLocally)
        #expect(record.balancePending)
    }

    @Test func deletingTwiceIsANoOp() throws {
        try Fixtures.seed(store, [Fixtures.account("a1")])
        try writer.delete(.account, id: "a1")
        try writer.delete(.account, id: "a1")
        #expect(try store.changes().count == 1)
    }

    @Test func transferCreatesTwoLegsAndOneChange() throws {
        let source = Fixtures.transaction("src", amount: -100, relatedId: "dst")
        let destination = Fixtures.transaction("dst", amount: 100, account: "acc-2", relatedId: "src")

        try writer.createTransfer(source: source, destination: destination,
                                  body: .object(["amount": .number(100)]))

        #expect(try store.records(.transaction).count == 2)
        let change = try #require(try store.changes().first)
        #expect(try store.changes().count == 1)
        #expect(change.changeTarget == .transfer)
        #expect(try change.payloadValue()["relatedId"] == .string("dst"))
        #expect(try change.payloadValue()["id"] == .string("src"))
        #expect(try #require(try store.record(.transaction, id: "dst")).balancePending)
    }

    @Test func deletingUnsentTransferLegRemovesBothLegs() throws {
        try writer.createTransfer(source: Fixtures.transaction("src", amount: -100, relatedId: "dst"),
                                  destination: Fixtures.transaction("dst", amount: 100, relatedId: "src"),
                                  body: .object([:]))

        try writer.delete(.transaction, id: "dst")

        #expect(try store.records(.transaction, includeDeleted: true).isEmpty)
        #expect(try store.changes().isEmpty)
    }

    @Test func deletingSyncedTransferLegHidesBothAndQueuesOneDelete() throws {
        try Fixtures.seed(store, [Fixtures.transaction("src", amount: -100, relatedId: "dst"),
                                  Fixtures.transaction("dst", amount: 100, relatedId: "src")])

        try writer.delete(.transaction, id: "src")

        #expect(try store.records(.transaction).isEmpty)
        let changes = try store.changes()
        #expect(changes.count == 1)
        #expect(changes.first?.rowId == "src")
        #expect(changes.first?.changeKind == .delete)
    }

    @Test func updatingLegOfUnsentTransferQueuesSeparateUpdate() throws {
        let source = Fixtures.transaction("src", amount: -100, relatedId: "dst")
        try writer.createTransfer(source: source, destination: Fixtures.transaction("dst", amount: 100, relatedId: "src"),
                                  body: .object([:]))
        var edited = source
        edited.description = "Rent share"

        try writer.update(edited, changes: .object(["description": .string("Rent share")]))

        #expect(try store.changes().map(\.changeTarget) == [.transfer, .transaction])
    }

    @Test func retryRequeuesFailedChangesForTheRow() throws {
        try Fixtures.seed(store, [Fixtures.account("a1")])
        var row = Fixtures.account("a1")
        row.name = "x"
        try writer.update(row, changes: .object(["name": .string("x")]))
        let change = try #require(try store.changes().first)
        change.changeStatus = .failed
        change.attempts = 1
        change.lastError = "nope"
        try store.save()

        try writer.retry(seq: change.seq)

        #expect(change.changeStatus == .queued)
        #expect(change.attempts == 0)
        #expect(change.lastError == nil)
    }

    @Test func discardRestoresServerVersion() throws {
        let synced = Fixtures.transaction("t1")
        try Fixtures.seed(store, [synced])
        var row = synced
        row.description = "edit"
        try writer.update(row, changes: .object(["description": .string("edit")]))
        let change = try #require(try store.changes().first)
        change.changeStatus = .failed
        try store.save()

        try writer.discard(seq: change.seq)

        let record = try #require(try store.record(.transaction, id: "t1"))
        #expect(try record.decoded(TransactionDTO.self).description == "Lunch")
        #expect(record.balancePending == false)
        #expect(try store.changes().isEmpty)
    }

    @Test func discardOfNeverConfirmedCreateRemovesRecord() throws {
        _ = try createLunch()
        let change = try #require(try store.changes().first)
        change.changeStatus = .failed
        try store.save()

        try writer.discard(seq: change.seq)

        #expect(try store.record(.transaction, id: "t1") == nil)
    }
}
```

- [ ] **Step 2: Run to see them fail**

Run: `xcodebuild test … -only-testing:GerFinTests/ChangeWriterTests -quiet`
Expected: build failure — `cannot find 'ChangeWriter' in scope`.

- [ ] **Step 3: Implement `ChangeWriter`**

`GerFin/Core/Sync/ChangeWriter.swift`:

```swift
import Foundation
import SwiftData

enum ChangeWriterError: Error, Equatable {
    case notFound
}

/// Applies a local edit and queues it for the server in one save (design §5). Merges only
/// into changes that were never sent: the engine bumps `attempts` before sending, and a
/// replayed create ignores a new payload, so merging into a sent change would lose the edit.
@MainActor
final class ChangeWriter {
    private let store: LocalStore
    private let now: () -> Date
    /// Called after every successful write (the app schedules a sync).
    var onWrite: () -> Void = {}

    init(store: LocalStore, now: @escaping () -> Date = Date.init) {
        self.store = store
        self.now = now
    }

    func create<Row: SyncDTO>(_ row: Row, body: JSONValue) throws {
        let stamp = now()
        var row = row
        row.clientModifiedAt = stamp
        let record = EntityRecord(table: Row.entity, stored: try StoredRow(row), confirmed: false)
        if Row.entity == .transaction { record.markBalancePending(base: nil) }
        store.context.insert(record)
        try enqueue(ChangeTarget(Row.entity), rowId: row.id, kind: .create,
                    payload: body.merging(.object(["id": .string(row.id), "clientModifiedAt": .date(stamp)])))
        try commit()
    }

    func update<Row: SyncDTO>(_ row: Row, changes: JSONValue) throws {
        guard let record = try store.record(Row.entity, id: row.id), !record.deletedLocally else {
            throw ChangeWriterError.notFound
        }
        let stamp = now()
        var row = row
        row.clientModifiedAt = stamp
        if Row.entity == .transaction { record.markBalancePending(base: record.json) }
        record.apply(try StoredRow(row))

        let body = changes.merging(.object(["clientModifiedAt": .date(stamp)]))
        let target = ChangeTarget(Row.entity)
        if let open = try store.changes(forRow: row.id).last,
           open.isUnsent, open.changeKind != .delete, open.changeTarget == target, open.rowId == row.id {
            try open.setPayload(try open.payloadValue().merging(body))
        } else {
            try enqueue(target, rowId: row.id, kind: .update, payload: body)
        }
        try commit()
    }

    func delete(_ table: SyncEntity, id: String) throws {
        guard let record = try store.record(table, id: id), !record.deletedLocally else { return }
        var legs = [record]
        if table == .transaction, let relatedId = try record.decoded(TransactionDTO.self).relatedTransactionId,
           let twin = try store.record(.transaction, id: relatedId) {
            legs.append(twin)
        }
        let changes = try uniqueChanges(forRows: legs.map(\.rowId))

        if let create = changes.first(where: { $0.changeKind == .create }), create.isUnsent {
            // The server never saw this row: forget it entirely.
            for change in changes { store.context.delete(change) }
            for leg in legs { store.context.delete(leg) }
        } else {
            for change in changes where change.isUnsent && change.changeKind == .update {
                store.context.delete(change)
            }
            for leg in legs {
                if table == .transaction { leg.markBalancePending(base: leg.json) }
                leg.deletedLocally = true
            }
            try enqueue(ChangeTarget(table), rowId: id, kind: .delete, payload: .object([:]))
        }
        try commit()
    }

    func createTransfer(source: TransactionDTO, destination: TransactionDTO, body: JSONValue) throws {
        let stamp = now()
        for var leg in [source, destination] {
            leg.clientModifiedAt = stamp
            let record = EntityRecord(table: .transaction, stored: try StoredRow(leg), confirmed: false)
            record.markBalancePending(base: nil)
            store.context.insert(record)
        }
        try enqueue(.transfer, rowId: source.id, kind: .create, payload: body.merging(.object([
            "id": .string(source.id),
            "relatedId": .string(destination.id),
            "clientModifiedAt": .date(stamp),
        ])))
        try commit()
    }

    /// Re-queues a failed change and the changes it blocked.
    func retry(seq: Int64) throws {
        guard let change = try store.change(seq: seq) else { return }
        for blocked in try uniqueChanges(forRows: change.rowIds) where blocked.changeStatus == .failed {
            blocked.changeStatus = .queued
            blocked.attempts = 0
            blocked.lastError = nil
        }
        try commit()
    }

    /// Drops a failed change and every later change for its rows, then restores each row to
    /// its server version (or removes it if the server never had it).
    func discard(seq: Int64) throws {
        guard let change = try store.change(seq: seq) else { return }
        let entity = change.changeTarget.entity
        let rowIds = change.rowIds
        for later in try uniqueChanges(forRows: rowIds) where later.seq >= seq {
            store.context.delete(later)
        }
        try store.save()

        for id in rowIds {
            guard let record = try store.record(entity, id: id), try !store.hasChanges(forRow: id) else { continue }
            if let server = record.serverJSON {
                record.apply(try entity.storedRow(from: JSONValue.decode(from: server)))
                record.deletedLocally = false
                record.balancePending = false
                record.balanceBase = nil
            } else {
                store.context.delete(record)
            }
        }
        try commit()
    }

    private func uniqueChanges(forRows ids: [String]) throws -> [PendingChange] {
        var seen = Set<PersistentIdentifier>()
        return try ids.flatMap { try store.changes(forRow: $0) }
            .filter { seen.insert($0.persistentModelID).inserted }
            .sorted { $0.seq < $1.seq }
    }

    private func enqueue(_ target: ChangeTarget, rowId: String, kind: ChangeKind, payload: JSONValue) throws {
        store.context.insert(try PendingChange(seq: try store.nextChangeSeq(), target: target, rowId: rowId,
                                               kind: kind, payload: payload, createdAt: now()))
    }

    private func commit() throws {
        try store.save()
        onWrite()
    }
}
```

- [ ] **Step 4: Run the tests**

Run: `xcodebuild test … -only-testing:GerFinTests/ChangeWriterTests -quiet`
Expected: PASS (18 tests).

- [ ] **Step 5: Commit**

```bash
git add GerFin/Core/Sync/ChangeWriter.swift GerFinTests/ChangeWriterTests.swift
git commit -m "feat(sync): queue local edits in an outbox"
```

---
### Task 4: Local reads and transaction repository

**Files:**
- Create: `GerFin/Shared/Repositories/LocalReader.swift`
- Create: `GerFin/Shared/Repositories/TransactionRepository.swift`
- Test: `GerFinTests/LocalReaderTests.swift`, `GerFinTests/TransactionRepositoryTests.swift`

**Interfaces:**
- Consumes: `LocalStore`, `ChangeWriter`, DTOs (Tasks 1–3).
- Produces:
  - `struct PendingEffect: Equatable, Sendable { let current: TransactionDTO?; let base: TransactionDTO? }` (`current == nil` for a deleted row).
  - `enum RowSyncStatus: Equatable, Sendable { case pending, failed }`.
  - `struct FailedChange: Identifiable, Equatable, Sendable { let id: Int64 /* seq */; let title: String; let message: String }`.
  - `@MainActor final class LocalReader` — `init(store: LocalStore)`; `var revision: Int`; `all<Row: SyncDTO>(_:) throws -> [Row]`; `transactions(from:to:) throws -> [TransactionDTO]`; `latestTransactions(limit:) throws -> [TransactionDTO]`; `settings() throws -> UserSettingsDTO?`; `rates() throws -> [String: Double]`; `lastSyncedAt() throws -> Date?`; `pendingEffects() throws -> [PendingEffect]`; `rowStatuses() throws -> [String: RowSyncStatus]`; `failedChanges() throws -> [FailedChange]`.
  - `@MainActor final class TransactionRepository` — `init(store:writer:makeId:)` (`makeId` defaults to `{ UUID().uuidString.lowercased() }`); `static func newId() -> String`; `create(type:amount:description:categoryId:accountId:date:) throws -> TransactionDTO`; `struct Edit` (all optional: `type, amount, description, categoryId, accountId, date`); `update(_ id: String, _ edit: Edit) throws`; `delete(_ id: String) throws`; `transfer(from:to:amount:destinationAmount:description:date:) throws -> (source: TransactionDTO, destination: TransactionDTO)`; `enum RepositoryError: Error, Equatable { case notFound, missingTransferCategories }`.

- [ ] **Step 1: Write the failing tests**

`GerFinTests/LocalReaderTests.swift`:

```swift
import Foundation
import Testing
@testable import GerFin

@MainActor
struct LocalReaderTests {
    let store: LocalStore
    let writer: ChangeWriter
    let reader: LocalReader

    init() throws {
        store = try Fixtures.store()
        writer = ChangeWriter(store: store)
        reader = LocalReader(store: store)
    }

    @Test func readsDecodedRowsExcludingDeleted() throws {
        try Fixtures.seed(store, [Fixtures.account("a1"), Fixtures.account("a2"), Fixtures.settings(baseCurrency: "USD")])
        try writer.delete(.account, id: "a2")

        #expect(try reader.all(AccountDTO.self).map(\.id) == ["a1"])
        #expect(try reader.settings()?.baseCurrency == "USD")
    }

    @Test func transactionsInRangeAndLatest() throws {
        try Fixtures.seed(store, [
            Fixtures.transaction("old", date: "2026-08-01T00:00:00Z"),
            Fixtures.transaction("new", date: "2026-10-08T00:00:00Z"),
        ])

        #expect(try reader.transactions(from: Fixtures.date("2026-10-01T00:00:00Z"), to: .distantFuture).map(\.id) == ["new"])
        #expect(try reader.latestTransactions(limit: 5).map(\.id) == ["new", "old"])
    }

    @Test func pendingEffectsCarryCurrentAndBase() throws {
        let synced = Fixtures.transaction("t1", amount: -100)
        try Fixtures.seed(store, [synced])
        var edited = synced
        edited.amount = -300
        try writer.update(edited, changes: .object(["amount": .number(-300)]))
        try writer.create(Fixtures.transaction("t2", amount: -50), body: .object([:]))
        try Fixtures.seed(store, [Fixtures.transaction("t3", amount: -10)])
        try writer.delete(.transaction, id: "t3")

        let effects = try reader.pendingEffects().sorted { ($0.current?.id ?? $0.base?.id ?? "") < ($1.current?.id ?? $1.base?.id ?? "") }
        #expect(effects.count == 3)
        #expect(effects[0].current?.amount == -300)
        #expect(effects[0].base?.amount == -100)
        #expect(effects[1].current?.id == "t2")
        #expect(effects[1].base == nil)
        #expect(effects[2].current == nil)
        #expect(effects[2].base?.id == "t3")
    }

    @Test func rowStatusesMarkPendingTransferLegsAndFailedRows() throws {
        try writer.createTransfer(source: Fixtures.transaction("src", amount: -1, relatedId: "dst"),
                                  destination: Fixtures.transaction("dst", amount: 1, relatedId: "src"),
                                  body: .object([:]))
        try writer.create(Fixtures.transaction("bad"), body: .object([:]))
        try #require(try store.changes(forRow: "bad").first).changeStatus = .failed
        try store.save()

        let statuses = try reader.rowStatuses()
        #expect(statuses["src"] == .pending)
        #expect(statuses["dst"] == .pending)
        #expect(statuses["bad"] == .failed)
    }

    @Test func failedChangesCarryTitleAndMessage() throws {
        try writer.create(Fixtures.transaction("t1", description: "Coffee"), body: .object([:]))
        let change = try #require(try store.changes().first)
        change.changeStatus = .failed
        change.lastError = "Category not found"
        try store.save()

        #expect(try reader.failedChanges() == [FailedChange(id: change.seq, title: "Coffee", message: "Category not found")])
    }

    @Test func lastSyncedAtAndRates() throws {
        #expect(try reader.lastSyncedAt() == nil)
        try store.state().lastSyncedAt = Fixtures.date("2026-10-09T08:00:00Z")
        try store.setRates(["VND": 25_000])
        try store.save()
        #expect(try reader.lastSyncedAt() == Fixtures.date("2026-10-09T08:00:00Z"))
        #expect(try reader.rates() == ["VND": 25_000])
    }
}
```

`GerFinTests/TransactionRepositoryTests.swift`:

```swift
import Foundation
import Testing
@testable import GerFin

@MainActor
struct TransactionRepositoryTests {
    let store: LocalStore
    let repository: TransactionRepository

    init() throws {
        store = try Fixtures.store()
        var counter = 0
        repository = TransactionRepository(store: store, writer: ChangeWriter(store: store),
                                           makeId: { counter += 1; return "id-\(counter)" })
    }

    private func payload(_ index: Int = 0) throws -> JSONValue {
        try store.changes()[index].payloadValue()
    }

    @Test func generatedIdsAreLowercase() {
        let id = TransactionRepository.newId()
        #expect(id == id.lowercased())
        #expect(UUID(uuidString: id) != nil)
    }

    @Test func createQueuesFullCreateBody() throws {
        let date = Fixtures.date("2026-10-09T12:00:00Z")
        let row = try repository.create(type: .expense, amount: -45_000, description: "Lunch",
                                        categoryId: "cat-1", accountId: "acc-1", date: date)

        #expect(row.id == "id-1")
        let body = try payload()
        #expect(body["type"] == .string("expense"))
        #expect(body["amount"] == .number(-45_000))
        #expect(body["categoryId"] == .string("cat-1"))
        #expect(body["accountId"] == .string("acc-1"))
        #expect(body["transactionDate"] == .date(date))
        #expect(body["id"] == .string("id-1"))
    }

    @Test func updateSendsOnlyEditedFields() throws {
        try Fixtures.seed(store, [Fixtures.transaction("t1")])

        try repository.update("t1", .init(description: "Dinner"))

        let body = try payload()
        #expect(body["description"] == .string("Dinner"))
        #expect(body["amount"] == nil)
        #expect(try #require(try store.record(.transaction, id: "t1")).decoded(TransactionDTO.self).description == "Dinner")
    }

    @Test func updateOfMissingTransactionThrows() {
        #expect(throws: TransactionRepository.RepositoryError.notFound) {
            try repository.update("missing", .init(amount: 1))
        }
    }

    @Test func transferBuildsLinkedLegsWithDefaultCategories() throws {
        try Fixtures.seed(store, [
            Fixtures.category("out", name: TransactionRepository.outgoingTransferCategory, type: "expense", isDefault: true),
            Fixtures.category("in", name: TransactionRepository.incomingTransferCategory, type: "income", isDefault: true),
        ])
        let date = Fixtures.date("2026-10-09T12:00:00Z")

        let legs = try repository.transfer(from: "acc-1", to: "acc-2", amount: 100, destinationAmount: 4,
                                           description: "Move", date: date)

        #expect(legs.source.amount == -100)
        #expect(legs.source.categoryId == "out")
        #expect(legs.source.relatedTransactionId == legs.destination.id)
        #expect(legs.destination.amount == 4)
        #expect(legs.destination.categoryId == "in")
        #expect(legs.destination.accountId == "acc-2")
        let body = try payload()
        #expect(body["sourceAccountId"] == .string("acc-1"))
        #expect(body["destinationAccountId"] == .string("acc-2"))
        #expect(body["amount"] == .number(100))
        #expect(body["destinationAmount"] == .number(4))
        #expect(body["relatedId"] == .string(legs.destination.id))
    }

    @Test func transferWithoutDefaultCategoriesThrows() {
        #expect(throws: TransactionRepository.RepositoryError.missingTransferCategories) {
            try repository.transfer(from: "a", to: "b", amount: 1, description: "x", date: .now)
        }
    }

    @Test func deleteQueuesDelete() throws {
        try Fixtures.seed(store, [Fixtures.transaction("t1")])
        try repository.delete("t1")
        #expect(try store.changes().first?.changeKind == .delete)
    }
}
```

- [ ] **Step 2: Run to see them fail**

Run: `xcodebuild test … -only-testing:GerFinTests/LocalReaderTests -only-testing:GerFinTests/TransactionRepositoryTests -quiet`
Expected: build failure — `cannot find 'LocalReader' in scope`.

- [ ] **Step 3: Implement `LocalReader`**

`GerFin/Shared/Repositories/LocalReader.swift`:

```swift
import Foundation

/// A transaction whose local change is not yet reflected in the pulled account balances.
struct PendingEffect: Equatable, Sendable {
    /// `nil` when the transaction was deleted locally.
    let current: TransactionDTO?
    /// The version already in the balances; `nil` for a transaction created on this device.
    let base: TransactionDTO?
}

enum RowSyncStatus: Equatable, Sendable {
    case pending, failed
}

struct FailedChange: Identifiable, Equatable, Sendable {
    /// The change's `seq`.
    let id: Int64
    let title: String
    let message: String
}

/// Read-only access to synced data for view models. Never returns `@Model` instances.
@MainActor
final class LocalReader {
    private let store: LocalStore

    init(store: LocalStore) {
        self.store = store
    }

    var revision: Int { store.revision }

    func all<Row: SyncDTO>(_ type: Row.Type) throws -> [Row] {
        try store.records(Row.entity).map { try $0.decoded(Row.self) }
    }

    func transactions(from start: Date, to end: Date) throws -> [TransactionDTO] {
        try store.transactionRecords(from: start, to: end).map { try $0.decoded(TransactionDTO.self) }
    }

    func latestTransactions(limit: Int) throws -> [TransactionDTO] {
        try store.latestTransactionRecords(limit: limit).map { try $0.decoded(TransactionDTO.self) }
    }

    func settings() throws -> UserSettingsDTO? {
        try all(UserSettingsDTO.self).first
    }

    func rates() throws -> [String: Double] {
        try store.rates()
    }

    func lastSyncedAt() throws -> Date? {
        try store.state().lastSyncedAt
    }

    func pendingEffects() throws -> [PendingEffect] {
        try store.records(.transaction, includeDeleted: true).filter(\.balancePending).map { record in
            PendingEffect(
                current: record.deletedLocally ? nil : try record.decoded(TransactionDTO.self),
                base: try record.balanceBase.map { try JSONCoding.makeDecoder().decode(TransactionDTO.self, from: $0) }
            )
        }
    }

    /// Sync state per row id; a failed change outranks a queued one.
    func rowStatuses() throws -> [String: RowSyncStatus] {
        var statuses: [String: RowSyncStatus] = [:]
        for change in try store.changes() {
            for id in change.rowIds where statuses[id] != .failed {
                statuses[id] = change.changeStatus == .failed ? .failed : .pending
            }
        }
        return statuses
    }

    func failedChanges() throws -> [FailedChange] {
        try store.changes(status: .failed).map { change in
            FailedChange(id: change.seq, title: try title(for: change),
                         message: change.lastError ?? String(localized: "errors.unexpected"))
        }
    }

    private func title(for change: PendingChange) throws -> String {
        let entity = change.changeTarget.entity
        guard let record = try store.record(entity, id: change.rowId) else {
            return String(localized: "sync.item.unknown")
        }
        switch entity {
        case .transaction: return try record.decoded(TransactionDTO.self).description
        case .account: return try record.decoded(AccountDTO.self).name
        case .category: return try record.decoded(CategoryDTO.self).name
        case .recurringTransaction: return try record.decoded(RecurringTransactionDTO.self).description
        case .budget: return String(localized: "sync.item.budget")
        case .userSettings: return String(localized: "sync.item.settings")
        }
    }
}
```

- [ ] **Step 4: Implement `TransactionRepository`**

`GerFin/Shared/Repositories/TransactionRepository.swift`:

```swift
import Foundation

/// Offline-first transaction edits: every call writes locally and queues the change.
@MainActor
final class TransactionRepository {
    /// Seeded default categories the server uses for transfers (must match `SeedDefaultCategories`).
    static let outgoingTransferCategory = "Outgoing transfer"
    static let incomingTransferCategory = "Incoming transfer"

    enum RepositoryError: Error, Equatable {
        case notFound
        case missingTransferCategories
    }

    struct Edit {
        var type: TransactionType? = nil
        var amount: Double? = nil
        var description: String? = nil
        var categoryId: String? = nil
        var accountId: String? = nil
        var date: Date? = nil
    }

    private let store: LocalStore
    private let writer: ChangeWriter
    private let makeId: () -> String

    init(store: LocalStore, writer: ChangeWriter, makeId: @escaping () -> String = TransactionRepository.newId) {
        self.store = store
        self.writer = writer
        self.makeId = makeId
    }

    /// The API's `uuid` validator only accepts lowercase.
    nonisolated static func newId() -> String {
        UUID().uuidString.lowercased()
    }

    @discardableResult
    func create(type: TransactionType, amount: Double, description: String, categoryId: String,
                accountId: String, date: Date) throws -> TransactionDTO {
        let row = TransactionDTO(id: makeId(), type: type, amount: amount, description: description,
                                 categoryId: categoryId, accountId: accountId, transactionDate: date)
        try writer.create(row, body: .object([
            "type": .string(type.rawValue),
            "amount": .number(amount),
            "description": .string(description),
            "categoryId": .string(categoryId),
            "accountId": .string(accountId),
            "transactionDate": .date(date),
        ]))
        return row
    }

    func update(_ id: String, _ edit: Edit) throws {
        guard let record = try store.record(.transaction, id: id), !record.deletedLocally else {
            throw RepositoryError.notFound
        }
        var row = try record.decoded(TransactionDTO.self)
        var changes: [String: JSONValue] = [:]
        if let type = edit.type { row.type = type; changes["type"] = .string(type.rawValue) }
        if let amount = edit.amount { row.amount = amount; changes["amount"] = .number(amount) }
        if let description = edit.description { row.description = description; changes["description"] = .string(description) }
        if let categoryId = edit.categoryId { row.categoryId = categoryId; changes["categoryId"] = .string(categoryId) }
        if let accountId = edit.accountId { row.accountId = accountId; changes["accountId"] = .string(accountId) }
        if let date = edit.date { row.transactionDate = date; changes["transactionDate"] = .date(date) }
        try writer.update(row, changes: .object(changes))
    }

    func delete(_ id: String) throws {
        try writer.delete(.transaction, id: id)
    }

    /// Two linked legs (source expense, destination income) sent as one `POST /transfers`.
    @discardableResult
    func transfer(from sourceAccountId: String, to destinationAccountId: String, amount: Double,
                  destinationAmount: Double? = nil, description: String,
                  date: Date) throws -> (source: TransactionDTO, destination: TransactionDTO) {
        let categories = try store.records(.category).map { try $0.decoded(CategoryDTO.self) }
        guard let outgoing = categories.first(where: { $0.isDefault && $0.type == "expense" && $0.name == Self.outgoingTransferCategory }),
              let incoming = categories.first(where: { $0.isDefault && $0.type == "income" && $0.name == Self.incomingTransferCategory })
        else { throw RepositoryError.missingTransferCategories }

        let sourceId = makeId()
        let destinationId = makeId()
        let magnitude = abs(amount)
        let source = TransactionDTO(id: sourceId, type: .expense, amount: -magnitude, description: description,
                                    categoryId: outgoing.id, accountId: sourceAccountId, transactionDate: date,
                                    relatedTransactionId: destinationId)
        let destination = TransactionDTO(id: destinationId, type: .income, amount: abs(destinationAmount ?? magnitude),
                                         description: description, categoryId: incoming.id,
                                         accountId: destinationAccountId, transactionDate: date,
                                         relatedTransactionId: sourceId)
        var body: [String: JSONValue] = [
            "sourceAccountId": .string(sourceAccountId),
            "destinationAccountId": .string(destinationAccountId),
            "amount": .number(magnitude),
            "description": .string(description),
            "transactionDate": .date(date),
        ]
        if let destinationAmount { body["destinationAmount"] = .number(abs(destinationAmount)) }
        try writer.createTransfer(source: source, destination: destination, body: .object(body))
        return (source, destination)
    }
}
```

- [ ] **Step 5: Run the tests**

Run: `xcodebuild test … -only-testing:GerFinTests/LocalReaderTests -only-testing:GerFinTests/TransactionRepositoryTests -quiet`
Expected: PASS (13 tests).

- [ ] **Step 6: Commit**

```bash
git add GerFin/Shared/Repositories GerFinTests/LocalReaderTests.swift GerFinTests/TransactionRepositoryTests.swift
git commit -m "feat(sync): add local reader and transaction repository"
```

---
### Task 5: Token pair and AuthSession

**Files:**
- Create: `GerFin/Core/Auth/TokenPair.swift`
- Create: `GerFin/Core/Auth/AuthSession.swift`
- Modify: `GerFin/Core/Storage/TokenStore.swift`, `GerFin/Core/Storage/KeychainTokenStore.swift`, `GerFin/Core/Storage/InMemoryTokenStore.swift`
- Modify: `GerFin/Shared/Session/SessionStore.swift`, `GerFin/Core/Network/LiveAPIClient.swift` (only the two `tokenStore.read()` call sites, to keep the build green), `GerFin/Features/Auth/AuthViewModel.swift` (one call)
- Test: `GerFinTests/AuthSessionTests.swift`, `GerFinTests/KeychainTokenStoreTests.swift`, `GerFinTests/SessionStoreTests.swift`, `GerFinTests/AuthViewModelTests.swift` (assertions on stored token)

**Interfaces:**
- Consumes: `LoginResponse` (Task 1).
- Produces:
  - `struct TokenPair: Codable, Equatable, Sendable { var accessToken: String; var refreshToken: String?; var accessExpiresAt: Date? }` with `init(accessToken:refreshToken:accessExpiresAt:)` (defaults `nil`) and `init(response: LoginResponse, now: Date)`.
  - `protocol TokenStore: Sendable { func read() -> TokenPair?; func save(_ tokens: TokenPair) throws; func delete() }`.
  - `InMemoryTokenStore(tokens: TokenPair? = nil)` and convenience `InMemoryTokenStore(token: String?)` (empty or nil → no tokens).
  - `protocol AccessTokenProvider: Sendable { func validAccessToken() async throws -> String?; func refreshAfterUnauthorized() async throws -> String }`.
  - `actor AuthSession: AccessTokenProvider` — `init(store: any TokenStore, now: @escaping @Sendable () -> Date = Date.init, onNeedsSignIn: @escaping @Sendable () async -> Void, refresher: @escaping @Sendable (String) async throws -> LoginResponse)`; `static let refreshMargin: TimeInterval = 60`.
  - `struct NoAccessToken: AccessTokenProvider` (for the unauthenticated refresh client).
  - `SessionStore`: `login(tokens: TokenPair) throws`, `logout()`, `var refreshToken: String?`, `var needsSignIn: Bool`.

- [ ] **Step 1: Write the failing tests**

`GerFinTests/AuthSessionTests.swift`:

```swift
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

        async let first = session.refreshAfterUnauthorized()
        async let second = session.refreshAfterUnauthorized()
        let tokens = try await [first, second]

        #expect(tokens == ["new-access", "new-access"])
        #expect(refresher.calls.withLock { $0 } == 1)
    }

    @Test func rejectedRefreshAsksForSignInAndKeepsTokens() async {
        let flag = Flag()
        let pair = TokenPair(accessToken: "a", refreshToken: "r")
        let (session, store) = makeSession(tokens: pair, refresher: Refresher(.failure(.unauthorized)), flag: flag)

        await #expect(throws: APIError.unauthorized) { try await session.refreshAfterUnauthorized() }
        #expect(flag.raised.withLock { $0 })
        #expect(store.read() == pair)
    }

    @Test func networkFailureDuringRefreshIsNotASignInProblem() async {
        let flag = Flag()
        let (session, _) = makeSession(tokens: TokenPair(accessToken: "a", refreshToken: "r"),
                                       refresher: Refresher(.failure(.network(.notConnectedToInternet))), flag: flag)

        await #expect(throws: APIError.network(.notConnectedToInternet)) { try await session.refreshAfterUnauthorized() }
        #expect(flag.raised.withLock { $0 } == false)
    }

    @Test func missingRefreshTokenAsksForSignIn() async {
        let flag = Flag()
        let (session, _) = makeSession(tokens: TokenPair(accessToken: "legacy"), refresher: Refresher(.success(Self.rotated)),
                                       flag: flag)

        #expect(try await session.validAccessToken() == "legacy")
        await #expect(throws: APIError.unauthorized) { try await session.refreshAfterUnauthorized() }
        #expect(flag.raised.withLock { $0 })
    }

    @Test func signedOutHasNoToken() async throws {
        let (session, _) = makeSession(tokens: nil, refresher: Refresher(.success(Self.rotated)))
        #expect(try await session.validAccessToken() == nil)
    }
}
```

Replace `GerFinTests/KeychainTokenStoreTests.swift`:

```swift
import Foundation
import Security
import Testing
@testable import GerFin

struct KeychainTokenStoreTests {
    @Test func roundTripsAndOverwrites() throws {
        let store = KeychainTokenStore(service: "com.gerfin.app.swift.tests.\(UUID().uuidString)")
        defer { store.delete() }

        #expect(store.read() == nil)
        let first = TokenPair(accessToken: "a1", refreshToken: "r1", accessExpiresAt: Date(timeIntervalSince1970: 1_800_000_000))
        try store.save(first)
        #expect(store.read() == first)
        let second = TokenPair(accessToken: "a2", refreshToken: "r2")
        try store.save(second)
        #expect(store.read() == second)
        store.delete()
        #expect(store.read() == nil)
    }

    @Test func readsLegacyPlainAccessToken() throws {
        let service = "com.gerfin.app.swift.tests.\(UUID().uuidString)"
        let store = KeychainTokenStore(service: service)
        defer { store.delete() }
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: "access_token",
            kSecValueData as String: Data("legacy-token".utf8),
        ]
        #expect(SecItemAdd(query as CFDictionary, nil) == errSecSuccess)

        #expect(store.read() == TokenPair(accessToken: "legacy-token"))
    }
}
```

Replace `GerFinTests/SessionStoreTests.swift`:

```swift
import Testing
@testable import GerFin

@MainActor
struct SessionStoreTests {
    @Test func startsSignedOutWithoutToken() {
        #expect(SessionStore(tokenStore: InMemoryTokenStore()).isAuthenticated == false)
        #expect(SessionStore(tokenStore: InMemoryTokenStore(token: "")).isAuthenticated == false)
    }

    @Test func startsSignedInWithStoredToken() {
        #expect(SessionStore(tokenStore: InMemoryTokenStore(token: "abc")).isAuthenticated)
    }

    @Test func loginStoresPairAndLogoutClearsIt() throws {
        let store = InMemoryTokenStore()
        let session = SessionStore(tokenStore: store)
        session.needsSignIn = true

        try session.login(tokens: TokenPair(accessToken: "abc", refreshToken: "r"))
        #expect(session.isAuthenticated)
        #expect(session.needsSignIn == false)
        #expect(session.refreshToken == "r")

        session.logout()
        #expect(session.isAuthenticated == false)
        #expect(store.read() == nil)
    }
}
```

In `GerFinTests/AuthViewModelTests.swift`, replace every `store.read() == "demo-token"` with `store.read()?.accessToken == "demo-token"` and every `store.read() == nil` with `store.read() == nil` (unchanged).

- [ ] **Step 2: Run to see them fail**

Run: `xcodebuild test … -only-testing:GerFinTests/AuthSessionTests -only-testing:GerFinTests/KeychainTokenStoreTests -only-testing:GerFinTests/SessionStoreTests -quiet`
Expected: build failure — `cannot find 'TokenPair' in scope`.

- [ ] **Step 3: Implement tokens and stores**

`GerFin/Core/Auth/TokenPair.swift`:

```swift
import Foundation

/// The bearer token plus what is needed to renew it.
struct TokenPair: Codable, Equatable, Sendable {
    var accessToken: String
    /// `nil` for a session created before refresh tokens existed.
    var refreshToken: String?
    /// `nil` when unknown (legacy token): never refreshed proactively.
    var accessExpiresAt: Date?

    init(accessToken: String, refreshToken: String? = nil, accessExpiresAt: Date? = nil) {
        self.accessToken = accessToken
        self.refreshToken = refreshToken
        self.accessExpiresAt = accessExpiresAt
    }

    init(response: LoginResponse, now: Date) {
        self.init(accessToken: response.accessToken, refreshToken: response.refreshToken,
                  accessExpiresAt: response.expiresIn.map { now.addingTimeInterval(TimeInterval($0)) })
    }
}
```

`GerFin/Core/Storage/TokenStore.swift`:

```swift
import Foundation

protocol TokenStore: Sendable {
    func read() -> TokenPair?
    func save(_ tokens: TokenPair) throws
    func delete()
}
```

`GerFin/Core/Storage/InMemoryTokenStore.swift`:

```swift
import Foundation
import Synchronization

/// Used by UI tests (`-uiTestStubAPI`), previews and unit tests.
final class InMemoryTokenStore: TokenStore {
    private let tokens: Mutex<TokenPair?>

    init(tokens: TokenPair? = nil) {
        self.tokens = Mutex(tokens)
    }

    /// A legacy-style session with only an access token; empty or `nil` means signed out.
    convenience init(token: String?) {
        self.init(tokens: token.flatMap { $0.isEmpty ? nil : TokenPair(accessToken: $0) })
    }

    func read() -> TokenPair? { tokens.withLock { $0 } }
    func save(_ tokens: TokenPair) throws { self.tokens.withLock { $0 = tokens } }
    func delete() { tokens.withLock { $0 = nil } }
}
```

`GerFin/Core/Storage/KeychainTokenStore.swift` — keep `KeychainError`, `service`, `account`, `init`, `baseQuery` and `delete()`; replace `read()` and `save(_:)`:

```swift
    func read() -> TokenPair? {
        var query = baseQuery
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var item: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess,
              let data = item as? Data else { return nil }
        if let pair = try? JSONDecoder().decode(TokenPair.self, from: data) { return pair }
        // Builds before refresh tokens stored the bare access token.
        let legacy = String(decoding: data, as: UTF8.self)
        return legacy.isEmpty ? nil : TokenPair(accessToken: legacy)
    }

    func save(_ tokens: TokenPair) throws {
        delete()
        var query = baseQuery
        query[kSecValueData as String] = try JSONEncoder().encode(tokens)
        query[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        let status = SecItemAdd(query as CFDictionary, nil)
        guard status == errSecSuccess else { throw KeychainError(status: status) }
    }
```

(The `try?` decode is a format probe: the fallback handles the legacy format.)

- [ ] **Step 4: Implement `AuthSession`**

`GerFin/Core/Auth/AuthSession.swift`:

```swift
import Foundation

/// Supplies bearer tokens to `LiveAPIClient`.
protocol AccessTokenProvider: Sendable {
    /// The token to send, refreshed first if it is about to expire; `nil` when signed out.
    func validAccessToken() async throws -> String?
    /// Called after a 401: returns a new token or throws `APIError.unauthorized`.
    func refreshAfterUnauthorized() async throws -> String
}

/// For the client that calls `/auth/refresh` itself (no bearer token).
struct NoAccessToken: AccessTokenProvider {
    func validAccessToken() async throws -> String? { nil }
    func refreshAfterUnauthorized() async throws -> String { throw APIError.unauthorized }
}

/// Keeps the session alive with rotating refresh tokens (design §8). A rejected refresh asks the
/// user to sign in again but never deletes tokens or local data.
actor AuthSession: AccessTokenProvider {
    /// Refresh this long before the access token expires.
    static let refreshMargin: TimeInterval = 60

    private let store: any TokenStore
    private let now: @Sendable () -> Date
    private let onNeedsSignIn: @Sendable () async -> Void
    private let refresher: @Sendable (String) async throws -> LoginResponse
    private var inFlight: Task<TokenPair, any Error>?

    init(store: any TokenStore, now: @escaping @Sendable () -> Date = Date.init,
         onNeedsSignIn: @escaping @Sendable () async -> Void,
         refresher: @escaping @Sendable (String) async throws -> LoginResponse) {
        self.store = store
        self.now = now
        self.onNeedsSignIn = onNeedsSignIn
        self.refresher = refresher
    }

    func validAccessToken() async throws -> String? {
        guard let pair = store.read() else { return nil }
        if pair.refreshToken != nil, let expiry = pair.accessExpiresAt,
           expiry.timeIntervalSince(now()) < Self.refreshMargin {
            return try await refresh().accessToken
        }
        return pair.accessToken
    }

    func refreshAfterUnauthorized() async throws -> String {
        try await refresh().accessToken
    }

    private func refresh() async throws -> TokenPair {
        if let inFlight { return try await inFlight.value }
        guard let refreshToken = store.read()?.refreshToken else {
            await onNeedsSignIn()
            throw APIError.unauthorized
        }
        let task = Task { [store, now, refresher] in
            let pair = TokenPair(response: try await refresher(refreshToken), now: now())
            try store.save(pair)
            return pair
        }
        inFlight = task
        defer { inFlight = nil }
        do {
            return try await task.value
        } catch APIError.unauthorized {
            await onNeedsSignIn()
            throw APIError.unauthorized
        }
    }
}
```

- [ ] **Step 5: Adapt `SessionStore` and the two call sites**

`GerFin/Shared/Session/SessionStore.swift`:

```swift
import Foundation
import Observation

@MainActor
@Observable
final class SessionStore {
    private(set) var isAuthenticated: Bool
    /// The refresh token was rejected: sync is paused until the user signs in again (data is kept).
    var needsSignIn = false
    @ObservationIgnored private let tokenStore: any TokenStore

    init(tokenStore: any TokenStore) {
        self.tokenStore = tokenStore
        isAuthenticated = !(tokenStore.read()?.accessToken.isEmpty ?? true)
    }

    var refreshToken: String? { tokenStore.read()?.refreshToken }

    func login(tokens: TokenPair) throws {
        try tokenStore.save(tokens)
        isAuthenticated = true
        needsSignIn = false
    }

    func logout() {
        tokenStore.delete()
        isAuthenticated = false
        needsSignIn = false
    }
}
```

`GerFin/Core/Network/LiveAPIClient.swift` — in `makeRequest(for:)` replace
`if endpoint.requiresAuth, let token = tokenStore.read(), !token.isEmpty {`
with
`if endpoint.requiresAuth, let token = tokenStore.read()?.accessToken, !token.isEmpty {`
(Task 6 replaces this file's token handling entirely.)

`GerFin/Features/Auth/AuthViewModel.swift` — in `logIn(email:password:)` replace
`try session.login(token: response.accessToken)` with
`try session.login(tokens: TokenPair(response: response, now: .now))`
(Task 7 replaces this with the session coordinator.)

- [ ] **Step 6: Run the tests**

Run: `xcodebuild test … -only-testing:GerFinTests -quiet`
Expected: PASS — every unit suite, including the new `AuthSessionTests` (7 tests).

- [ ] **Step 7: Commit**

```bash
git add GerFin/Core/Auth GerFin/Core/Storage GerFin/Shared/Session GerFin/Core/Network/LiveAPIClient.swift GerFin/Features/Auth/AuthViewModel.swift GerFinTests
git commit -m "feat(auth): store token pairs and refresh them in AuthSession"
```

---
### Task 6: LiveAPIClient uses AuthSession and retries once after 401

**Files:**
- Modify: `GerFin/Core/Network/LiveAPIClient.swift` (rewrite)
- Modify: `GerFin/App/AppEnvironment.swift` (construct `AuthSession` + `LiveAPIClient`)
- Modify: `GerFinTests/Support/StubURLProtocol.swift` (scripted sequence + request log)
- Test: `GerFinTests/LiveAPIClientTests.swift` (rewrite)

**Interfaces:**
- Consumes: `AccessTokenProvider`, `AuthSession`, `NoAccessToken` (Task 5), `Endpoints.refresh` (Task 1).
- Produces: `LiveAPIClient(baseURL: URL, tokens: any AccessTokenProvider, session: URLSession = .shared)`; `func makeRequest<R>(for: Endpoint<R>, token: String?) -> URLRequest`. A 401 on an authenticated endpoint triggers exactly one `refreshAfterUnauthorized()` and one retry; a 401 never logs out. `extension APIError { var isRetryable: Bool }` (network errors and 5xx).
- `StubURLProtocol.respond(sequence: [(status: Int, body: String)])`, `StubURLProtocol.requests: Mutex<[URLRequest]>`, `StubURLProtocol.reset()`.

- [ ] **Step 1: Extend `StubURLProtocol`**

Replace `GerFinTests/Support/StubURLProtocol.swift`:

```swift
import Foundation
import Synchronization

/// Intercepts URLSession traffic in tests. Suites using it must be `.serialized`.
final class StubURLProtocol: URLProtocol, @unchecked Sendable {
    typealias Handler = @Sendable (URLRequest) throws -> (HTTPURLResponse, Data)

    static let handler = Mutex<Handler?>(nil)
    static let requests = Mutex<[URLRequest]>([])
    static var lastRequest: URLRequest? { requests.withLock { $0.last } }

    static func reset() {
        handler.withLock { $0 = nil }
        requests.withLock { $0 = [] }
    }

    static func respond(status: Int, body: String) {
        respond(sequence: [(status, body)])
    }

    /// Replies in order; the last reply repeats once the sequence is used up.
    static func respond(sequence: [(status: Int, body: String)]) {
        let queue = ReplyQueue(sequence)
        handler.withLock {
            $0 = { request in
                let (status, body) = queue.next()
                return (HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!, Data(body.utf8))
            }
        }
    }

    static func fail(with error: URLError) {
        handler.withLock { $0 = { _ in throw error } }
    }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        Self.requests.withLock { $0.append(request) }
        guard let handler = Self.handler.withLock({ $0 }) else {
            client?.urlProtocol(self, didFailWithError: URLError(.unknown))
            return
        }
        do {
            let (response, data) = try handler(request)
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: data)
            client?.urlProtocolDidFinishLoading(self)
        } catch {
            client?.urlProtocol(self, didFailWithError: error)
        }
    }

    override func stopLoading() {}
}

/// Scripted replies shared with the `@Sendable` handler (a `Mutex` cannot be captured directly).
private final class ReplyQueue: Sendable {
    private let replies: Mutex<[(status: Int, body: String)]>

    init(_ replies: [(status: Int, body: String)]) {
        self.replies = Mutex(replies)
    }

    func next() -> (status: Int, body: String) {
        replies.withLock { queue in queue.count > 1 ? queue.removeFirst() : queue[0] }
    }
}
```

- [ ] **Step 2: Write the failing tests**

Replace `GerFinTests/LiveAPIClientTests.swift`:

```swift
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

        func refreshAfterUnauthorized() async throws -> String {
            refreshes += 1
            if let refreshError { throw refreshError }
            token = "fresh"
            return "fresh"
        }

        func failRefresh(with error: APIError) { refreshError = error }
    }

    private let profileJSON = #"{"id":"u1","email":"a@b.co"}"#
    private let unauthorizedJSON = #"{"statusCode":401,"message":"Unauthorized","error":"Unauthorized"}"#

    private func makeClient(token: String? = "tok", base: String = "http://localhost:3000/api/v1") -> (LiveAPIClient, FakeTokens) {
        StubURLProtocol.reset()
        let tokens = FakeTokens(token: token)
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [StubURLProtocol.self]
        return (LiveAPIClient(baseURL: URL(string: base)!, tokens: tokens, session: URLSession(configuration: configuration)), tokens)
    }

    private var sentAuthorizations: [String?] {
        StubURLProtocol.requests.withLock { $0.map { $0.value(forHTTPHeaderField: "Authorization") } }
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
        StubURLProtocol.respond(status: 200, body: #"{"changes":{"accounts":[],"categories":[],"transactions":[],"budgets":[],"recurringTransactions":[],"userSettings":[]},"deleted":[],"cursor":0,"hasMore":false}"#)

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
```

- [ ] **Step 3: Run to see them fail**

Run: `xcodebuild test … -only-testing:GerFinTests/LiveAPIClientTests -quiet`
Expected: build failure — `extra argument 'tokens' in call` / `value of type 'APIError' has no member 'isRetryable'`.

- [ ] **Step 4: Implement**

Replace `GerFin/Core/Network/LiveAPIClient.swift`:

```swift
import Foundation

final class LiveAPIClient: APIClient {
    private let baseURL: URL
    private let tokens: any AccessTokenProvider
    private let session: URLSession

    init(baseURL: URL, tokens: any AccessTokenProvider, session: URLSession = .shared) {
        self.baseURL = baseURL
        self.tokens = tokens
        self.session = session
    }

    func send<Response>(_ endpoint: Endpoint<Response>) async throws -> Response {
        let token = endpoint.requiresAuth ? try await tokens.validAccessToken() : nil
        let (data, http) = try await perform(endpoint, token: token)
        guard http.statusCode == 401, endpoint.requiresAuth else {
            return try decode(endpoint, data: data, response: http)
        }
        // One refresh and one retry; a second 401 is returned as is.
        let fresh = try await tokens.refreshAfterUnauthorized()
        let (retryData, retryResponse) = try await perform(endpoint, token: fresh)
        return try decode(endpoint, data: retryData, response: retryResponse)
    }

    func makeRequest<Response>(for endpoint: Endpoint<Response>, token: String?) -> URLRequest {
        var url = baseURL.appending(path: endpoint.path)
        if !endpoint.queryItems.isEmpty {
            url.append(queryItems: endpoint.queryItems)
        }
        var request = URLRequest(url: url, timeoutInterval: 30)
        request.httpMethod = endpoint.method.rawValue
        request.httpBody = endpoint.body
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if endpoint.body != nil {
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        if let token, !token.isEmpty {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        return request
    }

    private func perform<Response>(_ endpoint: Endpoint<Response>, token: String?) async throws -> (Data, HTTPURLResponse) {
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: makeRequest(for: endpoint, token: token))
        } catch let error as URLError {
            throw APIError.network(error.code)
        } catch {
            throw APIError.network(.unknown)
        }
        guard let http = response as? HTTPURLResponse else { throw APIError.invalidResponse }
        return (data, http)
    }

    private func decode<Response>(_ endpoint: Endpoint<Response>, data: Data, response: HTTPURLResponse) throws -> Response {
        switch response.statusCode {
        case 200..<300:
            do {
                return try JSONCoding.makeDecoder().decode(Response.self, from: data)
            } catch {
                throw APIError.decoding(String(describing: error))
            }
        case 401:
            throw APIError.unauthorized
        default:
            let message = (try? JSONDecoder().decode(ErrorBody.self, from: data))?.message
                ?? HTTPURLResponse.localizedString(forStatusCode: response.statusCode)
            throw APIError.server(status: response.statusCode, message: message)
        }
    }
}
```

Append to `GerFin/Core/Network/APIError.swift`:

```swift
extension APIError {
    /// Worth retrying later with backoff: no connection or a server-side failure.
    var isRetryable: Bool {
        switch self {
        case .network: true
        case .server(let status, _): status >= 500
        case .unauthorized, .decoding, .invalidResponse: false
        }
    }
}
```

In `GerFin/App/AppEnvironment.swift`, replace the live branch of `make(arguments:info:)` (from `let tokenStore = KeychainTokenStore()` to the `return`) with:

```swift
        let tokenStore = KeychainTokenStore()
        let session = SessionStore(tokenStore: tokenStore)
        let baseURL = apiBaseURL(from: info)
        let refreshClient = LiveAPIClient(baseURL: baseURL, tokens: NoAccessToken())
        let auth = AuthSession(
            store: tokenStore,
            onNeedsSignIn: { await MainActor.run { session.needsSignIn = true } },
            refresher: { try await refreshClient.send(Endpoints.refresh(token: $0)) }
        )
        return AppEnvironment(session: session, api: LiveAPIClient(baseURL: baseURL, tokens: auth))
```

- [ ] **Step 5: Run the tests**

Run: `xcodebuild test … -only-testing:GerFinTests -quiet`
Expected: PASS — all suites (`AppEnvironmentTests.defaultSelectsLiveClient` still passes).

- [ ] **Step 6: Commit**

```bash
git add GerFin/Core/Network GerFin/App/AppEnvironment.swift GerFinTests/Support/StubURLProtocol.swift GerFinTests/LiveAPIClientTests.swift
git commit -m "feat(auth): refresh the access token once after a 401"
```

---
### Task 7: Session coordinator (sign-in owner guard, log out)

**Files:**
- Create: `GerFin/Shared/Session/SessionCoordinator.swift`
- Modify: `GerFin/Features/Auth/AuthViewModel.swift`, `GerFin/App/AppEnvironment.swift`, `GerFin/App/RootView.swift`, `GerFin/Core/Network/StubAPIClient.swift` (demo replies)
- Test: `GerFinTests/SessionCoordinatorTests.swift`, `GerFinTests/AuthViewModelTests.swift`, `GerFinTests/StubAPIClientTests.swift`, `GerFinTests/AppEnvironmentTests.swift`

**Interfaces:**
- Consumes: `SessionStore.login(tokens:)`, `TokenPair(response:now:)` (Task 5), `LocalStore` (Task 2), `Endpoints.me/logout` (Task 1).
- Produces:
  - `@MainActor final class SessionCoordinator` — `init(api:session:store:now:)`; `var onSignedIn: () -> Void`; `func signIn(with response: LoginResponse) async throws`; `func hasUnsyncedChanges() throws -> Bool`; `func logOut() async throws`.
  - `AuthViewModel(api: any APIClient, coordinator: SessionCoordinator)`.
  - `AppEnvironment` gains `store: LocalStore` and `coordinator: SessionCoordinator`.
  - Stub demo replies: `auth/login` returns a refresh token and `expires_in`; `users/me` → `{"id":"demo-user",…}`; `auth/logout`.

- [ ] **Step 1: Write the failing tests**

`GerFinTests/SessionCoordinatorTests.swift`:

```swift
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
        coordinator = SessionCoordinator(api: api, session: session, store: store,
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

        #expect(tokens.read() == TokenPair(accessToken: "a", refreshToken: "r",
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
        #expect(try store.changes().count == 1)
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
}
```

In `GerFinTests/AuthViewModelTests.swift`:
- change the `init()` to

```swift
    init() throws {
        let api = StubAPIClient()
        let store = InMemoryTokenStore()
        let session = SessionStore(tokenStore: store)
        self.api = api
        self.store = store
        self.session = session
        let coordinator = SessionCoordinator(api: api, session: session, store: try Fixtures.store())
        self.model = AuthViewModel(api: api, coordinator: coordinator)
    }
```

- in `signUpRegistersThenLogsIn`, expect `["auth/register", "auth/login", "users/me"]`;
- in `loginSuccessAuthenticatesWithTrimmedEmail`, keep `try body(of: try #require(api.requests.first))` (login is still first) and add `#expect(store.read()?.refreshToken == "demo-refresh")`.

In `GerFinTests/StubAPIClientTests.swift`, inside `demoRepliesDecodeForEveryEndpoint` add:

```swift
        #expect(try await api.send(Endpoints.login(email: "a@b.co", password: "x")).refreshToken == "demo-refresh")
        #expect(try await api.send(Endpoints.me()).id == "demo-user")
        _ = try await api.send(Endpoints.logout(refreshToken: "demo-refresh"))
```

In `GerFinTests/AppEnvironmentTests.swift`, `stubArgumentSelectsStubClientAndFreshSession` additionally expects `try environment.store.records(.account).isEmpty`.

- [ ] **Step 2: Run to see them fail**

Run: `xcodebuild test … -only-testing:GerFinTests/SessionCoordinatorTests -only-testing:GerFinTests/AuthViewModelTests -quiet`
Expected: build failure — `cannot find 'SessionCoordinator' in scope`.

- [ ] **Step 3: Implement `SessionCoordinator`**

`GerFin/Shared/Session/SessionCoordinator.swift`:

```swift
import Foundation

/// Sign-in and sign-out steps that touch both the token store and the local database (design §8).
@MainActor
final class SessionCoordinator {
    private let api: any APIClient
    private let session: SessionStore
    private let store: LocalStore
    private let now: () -> Date
    /// Called after a successful sign-in (the app starts a sync).
    var onSignedIn: () -> Void = {}

    init(api: any APIClient, session: SessionStore, store: LocalStore, now: @escaping () -> Date = Date.init) {
        self.api = api
        self.session = session
        self.store = store
        self.now = now
    }

    /// Stores the tokens, then wipes local data if it belongs to a different user.
    func signIn(with response: LoginResponse) async throws {
        try session.login(tokens: TokenPair(response: response, now: now()))
        let profile: UserProfile
        do {
            profile = try await api.send(Endpoints.me())
        } catch {
            session.logout()
            throw error
        }
        if try store.state().ownerUserId != profile.id {
            try store.wipe()
            try store.state().ownerUserId = profile.id
            try store.save()
        }
        onSignedIn()
    }

    func hasUnsyncedChanges() throws -> Bool {
        try !store.changes().isEmpty
    }

    func logOut() async throws {
        // Best effort: ending the server session early must not block signing out on this device.
        _ = try? await api.send(Endpoints.logout(refreshToken: session.refreshToken))
        session.logout()
        try store.wipe()
    }
}
```

- [ ] **Step 4: Wire it**

`GerFin/Features/Auth/AuthViewModel.swift`:
- replace `@ObservationIgnored private let session: SessionStore` with `@ObservationIgnored private let coordinator: SessionCoordinator`;
- replace the initializer with

```swift
    init(api: any APIClient, coordinator: SessionCoordinator) {
        self.api = api
        self.coordinator = coordinator
    }
```

- replace `logIn(email:password:)` with

```swift
    private func logIn(email: String, password: String) async throws {
        let response = try await api.send(Endpoints.login(email: email, password: password))
        try await coordinator.signIn(with: response)
    }
```

`GerFin/Core/Network/StubAPIClient.swift` — in `demoReplies` replace the `auth/login` entry and add two entries:

```swift
        "auth/login": .json(#"{"access_token":"demo-token","refresh_token":"demo-refresh","expires_in":3600}"#),
        "users/me": .json(#"{"id":"demo-user","email":"demo@gerfin.app"}"#),
        "auth/logout": .json(#"{"message":"Logged out"}"#),
```

Replace `GerFin/App/AppEnvironment.swift`:

```swift
import Foundation

/// Composition root: decides which token store, API client and database the app runs with.
@MainActor
struct AppEnvironment {
    static let stubLaunchArgument = "-uiTestStubAPI"

    let session: SessionStore
    let api: any APIClient
    let store: LocalStore
    let coordinator: SessionCoordinator

    static func make(
        arguments: [String] = ProcessInfo.processInfo.arguments,
        info: [String: Any] = Bundle.main.infoDictionary ?? [:]
    ) -> AppEnvironment {
        if arguments.contains(stubLaunchArgument) {
            return assemble(session: SessionStore(tokenStore: InMemoryTokenStore()), api: StubAPIClient(),
                            store: openStore(inMemory: true))
        }
        let tokenStore = KeychainTokenStore()
        let session = SessionStore(tokenStore: tokenStore)
        let baseURL = apiBaseURL(from: info)
        let refreshClient = LiveAPIClient(baseURL: baseURL, tokens: NoAccessToken())
        let auth = AuthSession(
            store: tokenStore,
            onNeedsSignIn: { await MainActor.run { session.needsSignIn = true } },
            refresher: { try await refreshClient.send(Endpoints.refresh(token: $0)) }
        )
        return assemble(session: session, api: LiveAPIClient(baseURL: baseURL, tokens: auth),
                        store: openStore(inMemory: false))
    }

    static func apiBaseURL(from info: [String: Any]) -> URL {
        guard let raw = info["APIBaseURL"] as? String, let url = URL(string: raw), url.scheme != nil else {
            fatalError("APIBaseURL missing or invalid in Info.plist — check Config/*.xcconfig")
        }
        return url
    }

    private static func assemble(session: SessionStore, api: any APIClient, store: LocalStore) -> AppEnvironment {
        AppEnvironment(session: session, api: api, store: store,
                       coordinator: SessionCoordinator(api: api, session: session, store: store))
    }

    private static func openStore(inMemory: Bool) -> LocalStore {
        do {
            return try LocalStore(inMemory: inMemory)
        } catch {
            fatalError("Cannot open the local database: \(error)")
        }
    }
}
```

`GerFin/App/RootView.swift` — construct the auth model with the coordinator:

```swift
                AuthView(model: AuthViewModel(api: environment.api, coordinator: environment.coordinator))
```

Replace the `#Preview` body in `GerFin/Features/Auth/AuthView.swift` (it currently builds `AuthViewModel(api:session:)`) with:

```swift
    let session = SessionStore(tokenStore: InMemoryTokenStore())
    let api = StubAPIClient()
    // try! is acceptable in previews only.
    return AuthView(model: AuthViewModel(api: api, coordinator: SessionCoordinator(api: api, session: session,
                                                                                    store: try! LocalStore(inMemory: true))))
```

- [ ] **Step 5: Run the tests**

Run: `xcodebuild test … -only-testing:GerFinTests -quiet`
Expected: PASS — all suites.

- [ ] **Step 6: Commit**

```bash
git add GerFin/Shared/Session GerFin/Features/Auth GerFin/App GerFin/Core/Network/StubAPIClient.swift GerFinTests
git commit -m "feat(auth): guard local data by owner on sign-in and wipe on log out"
```

---
### Task 8: Sync engine — run loop and push

**Files:**
- Create: `GerFin/Core/Sync/SyncStatus.swift`
- Create: `GerFin/Core/Sync/NetworkMonitor.swift`
- Create: `GerFin/Core/Sync/SyncEngine.swift`
- Modify: `GerFin/Core/Network/StubAPIClient.swift` (method-aware keys, reply sequences, send hook)
- Test: `GerFinTests/SyncEnginePushTests.swift`, `GerFinTests/StubAPIClientTests.swift`

**Interfaces:**
- Consumes: `LocalStore`, `PendingChange`, `ChangeWriter`, `Endpoints.push`, `APIError.isRetryable` (Tasks 1–6).
- Produces:
  - `@MainActor @Observable final class SyncStatus` — `enum Phase: Equatable { case idle, syncing, offline, needsSignIn, error(String) }`; `phase`, `lastSyncedAt: Date?`, `pendingCount`, `failedCount`.
  - `@MainActor protocol NetworkMonitoring: AnyObject { var isOnline: Bool { get }; var onChange: (Bool) -> Void { get set } }`; `NetworkMonitor` (NWPathMonitor); `FixedNetworkMonitor(isOnline:)` with settable `isOnline`.
  - `@MainActor final class SyncEngine` — `init(store:api:network:status:now:sleep:)`; `let status: SyncStatus`; `func requestSync(after: Duration = .zero)`; `func syncNow() async`; `func refreshCounts()`; `private(set) var backoff: Duration`; `static let blockedMessage: String`. In this task a run is: offline check → push → `lastSyncedAt`. Task 9 adds pull and rates.
  - `StubAPIClient`: `Request` gains `method: HTTPMethod`; replies resolve `"METHOD path"` before `"path"`; `setReplies(_ replies: [Reply], for key: String)` (in order, last one repeats); `setOnSend(_ hook: (@Sendable (Request) async -> Void)?)`.

- [ ] **Step 1: Upgrade `StubAPIClient` (test first)**

Append to `GerFinTests/StubAPIClientTests.swift`:

```swift
    @Test func methodSpecificReplyWinsOverPathReply() async throws {
        let api = StubAPIClient(replies: ["transactions/t1": .json(#"{"a":1}"#),
                                          "DELETE transactions/t1": .json(#"{"deleted":true}"#)])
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
```

Replace the body of `GerFin/Core/Network/StubAPIClient.swift` above `extension StubAPIClient` with:

```swift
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
        let request = Request(method: endpoint.method, path: endpoint.path, body: endpoint.body)
        log.withLock { $0.append(request) }
        if let hook = hook.withLock({ $0 }) { await hook(request) }
        switch nextReply(for: request) {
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
```

(Keep `extension StubAPIClient { static let demoReplies … }` unchanged.)

- [ ] **Step 2: Write the failing engine tests**

`GerFinTests/SyncEnginePushTests.swift`:

```swift
import Foundation
import Synchronization
import Testing
@testable import GerFin

@MainActor
struct SyncEnginePushTests {
    /// Counts `now()` calls: one per confirmed push plus one per completed run.
    final class Clock: Sendable {
        let calls = Mutex(0)
    }

    let api = StubAPIClient(replies: [:])
    let store: LocalStore
    let writer: ChangeWriter
    let network = FixedNetworkMonitor(isOnline: true)
    let clock = Clock()
    let engine: SyncEngine

    init() throws {
        store = try Fixtures.store()
        writer = ChangeWriter(store: store)
        let clock = clock
        // Backoff retries are recorded in `engine.backoff`; the delayed run itself is cancelled.
        engine = SyncEngine(store: store, api: api, network: network,
                            now: { clock.calls.withLock { $0 += 1 }; return Date() },
                            sleep: { _ in throw CancellationError() })
    }

    private func reply(_ row: TransactionDTO) throws -> StubAPIClient.Reply {
        .json(String(decoding: try JSONCoding.makeEncoder().encode(row), as: UTF8.self))
    }

    private func pushes() -> [String] {
        api.requests.map { "\($0.method.rawValue) \($0.path)" }
    }

    @Test func pushesQueuedChangesInOrderAndAppliesReplies() async throws {
        try writer.create(Fixtures.transaction("t1", description: "lunch"), body: .object(["description": .string("lunch")]))
        try Fixtures.seed(store, [Fixtures.account("a1")])
        var account = Fixtures.account("a1")
        account.name = "Wallet"
        try writer.update(account, changes: .object(["name": .string("Wallet")]))
        api.setReply(try reply(Fixtures.transaction("t1", description: "Lunch (server)")), for: "POST transactions")
        api.setReply(.json(#"{"id":"a1","name":"Wallet","currency":"VND","balance":1000000,"isActive":true,"baseCurrency":"VND"}"#),
                     for: "PATCH accounts/a1")

        await engine.syncNow()

        #expect(pushes() == ["POST transactions", "PATCH accounts/a1"])
        #expect(try store.changes().isEmpty)
        let record = try #require(try store.record(.transaction, id: "t1"))
        #expect(try record.decoded(TransactionDTO.self).description == "Lunch (server)")
        #expect(record.serverJSON == record.json)
        #expect(record.confirmedAt != nil)
        #expect(engine.status.phase == .idle)
        #expect(engine.status.lastSyncedAt != nil)
        #expect(engine.status.pendingCount == 0)
    }

    @Test func requestBodiesUseMethodsAndPaths() async throws {
        try Fixtures.seed(store, [Fixtures.transaction("t1"), Fixtures.settings()])
        try writer.delete(.transaction, id: "t1")
        var settings = Fixtures.settings()
        settings.baseCurrency = "USD"
        try writer.update(settings, changes: .object(["baseCurrency": .string("USD")]))
        api.setReply(.json(#"{"message":"deleted"}"#), for: "DELETE transactions/t1")
        api.setReply(.json(#"{"id":"settings-1","cashFlowMonths":3,"yearOverYearYears":2,"baseCurrency":"USD","defaultAccountId":null}"#),
                     for: "PATCH users/settings")

        await engine.syncNow()

        #expect(pushes() == ["DELETE transactions/t1", "PATCH users/settings"])
        #expect(api.requests[0].body == nil)
        let body = try JSONValue.decode(from: try #require(api.requests[1].body))
        #expect(body["baseCurrency"] == .string("USD"))
        #expect(body["clientModifiedAt"] != nil)
        // A confirmed delete keeps the hidden transaction until its balance effect settles (Task 9).
        #expect(try #require(try store.record(.transaction, id: "t1")).deletedLocally)
    }

    @Test func transferIsOnePostAndConfirmsBothLegs() async throws {
        try writer.createTransfer(source: Fixtures.transaction("src", amount: -5, relatedId: "dst"),
                                  destination: Fixtures.transaction("dst", amount: 5, account: "acc-2", relatedId: "src"),
                                  body: .object(["amount": .number(5)]))
        let src = Fixtures.transaction("src", amount: -5, relatedId: "dst")
        let dst = Fixtures.transaction("dst", amount: 5, account: "acc-2", relatedId: "src")
        let pair = #"{"sourceTransaction":"# + String(decoding: try JSONCoding.makeEncoder().encode(src), as: UTF8.self)
            + #","destinationTransaction":"# + String(decoding: try JSONCoding.makeEncoder().encode(dst), as: UTF8.self) + "}"
        api.setReply(.json(pair), for: "POST transfers")

        await engine.syncNow()

        #expect(pushes() == ["POST transfers"])
        #expect(try store.record(.transaction, id: "src")?.confirmedAt != nil)
        #expect(try store.record(.transaction, id: "dst")?.serverJSON != nil)
    }

    @Test func editDuringInFlightCreateIsKept() async throws {
        let row = Fixtures.transaction("t1", description: "first")
        try writer.create(row, body: .object(["description": .string("first")]))
        api.setReply(try reply(row), for: "POST transactions")
        let writer = writer
        api.setOnSend { request in
            guard request.method == .post else { return }
            await MainActor.run {
                var edited = row
                edited.description = "second"
                do {
                    try writer.update(edited, changes: .object(["description": .string("second")]))
                } catch {
                    Issue.record("update failed: \(error)")
                }
            }
        }

        await engine.syncNow()

        let record = try #require(try store.record(.transaction, id: "t1"))
        #expect(try record.decoded(TransactionDTO.self).description == "second")
        // The edit is still queued as its own update; the push reply did not overwrite it.
        #expect(pushes() == ["POST transactions"])
        let remaining = try store.changes()
        #expect(remaining.count == 1)
        #expect(remaining.first?.changeKind == .update)
    }

    @Test func resendsChangeWithPriorAttempts() async throws {
        try writer.create(Fixtures.transaction("t1"), body: .object([:]))
        try #require(try store.changes().first).attempts = 1
        try store.save()
        api.setReply(try reply(Fixtures.transaction("t1")), for: "POST transactions")

        await engine.syncNow()

        #expect(pushes() == ["POST transactions"])
        #expect(try store.changes().isEmpty)
    }

    @Test func goneRemovesRecordAndItsChanges() async throws {
        try Fixtures.seed(store, [Fixtures.account("a1")])
        var account = Fixtures.account("a1")
        account.name = "x"
        try writer.update(account, changes: .object(["name": .string("x")]))
        try #require(try store.changes().first).attempts = 1
        try store.save()
        account.name = "y"
        try writer.update(account, changes: .object(["name": .string("y")]))
        api.setReply(.failure(.server(status: 410, message: "This item was deleted")), for: "PATCH accounts/a1")

        await engine.syncNow()

        #expect(try store.record(.account, id: "a1") == nil)
        #expect(try store.changes().isEmpty)
        #expect(pushes() == ["PATCH accounts/a1"])
    }

    @Test func rejectionFailsTheChangeAndBlocksLaterOnesForThatRow() async throws {
        try writer.create(Fixtures.transaction("bad"), body: .object([:]))
        try #require(try store.changes().first).attempts = 1
        try store.save()
        var edited = Fixtures.transaction("bad")
        edited.description = "edit"
        try writer.update(edited, changes: .object(["description": .string("edit")]))
        try writer.create(Fixtures.transaction("good"), body: .object([:]))
        api.setReplies([.failure(.server(status: 422, message: "Category not found")), try reply(Fixtures.transaction("good"))],
                       for: "POST transactions")

        await engine.syncNow()

        let bad = try store.changes(forRow: "bad")
        #expect(bad.map(\.changeStatus) == [.failed, .failed])
        #expect(bad.first?.lastError == "Category not found")
        #expect(bad.last?.lastError == SyncEngine.blockedMessage)
        #expect(try store.hasChanges(forRow: "good") == false)
        #expect(pushes() == ["POST transactions", "POST transactions"])
        #expect(engine.status.failedCount == 2)
    }

    @Test func networkErrorStopsTheRunAndBacksOff() async throws {
        try writer.create(Fixtures.transaction("t1"), body: .object([:]))
        try writer.create(Fixtures.transaction("t2"), body: .object([:]))
        api.setReply(.failure(.network(.notConnectedToInternet)), for: "POST transactions")

        await engine.syncNow()

        #expect(pushes() == ["POST transactions"])
        #expect(try store.changes().map(\.changeStatus) == [.queued, .queued])
        #expect(engine.backoff == .seconds(2))
        #expect(engine.status.lastSyncedAt == nil)
        await engine.syncNow()
        #expect(engine.backoff == .seconds(4))
    }

    @Test func unauthorizedPausesForSignIn() async throws {
        try writer.create(Fixtures.transaction("t1"), body: .object([:]))
        api.setReply(.failure(.unauthorized), for: "POST transactions")

        await engine.syncNow()

        #expect(engine.status.phase == .needsSignIn)
        #expect(try store.changes().count == 1)
    }

    @Test func offlineSkipsTheRun() async throws {
        try writer.create(Fixtures.transaction("t1"), body: .object([:]))
        network.isOnline = false

        await engine.syncNow()

        #expect(api.requests.isEmpty)
        #expect(engine.status.phase == .offline)
        #expect(engine.status.pendingCount == 1)
    }

    @Test func overlappingRequestsRunExactlyOneFollowUp() async throws {
        try writer.create(Fixtures.transaction("t1"), body: .object([:]))
        api.setReply(try reply(Fixtures.transaction("t1")), for: "POST transactions")
        let engine = engine
        api.setOnSend { _ in
            await MainActor.run {
                Task { await engine.syncNow() }
                Task { await engine.syncNow() }
            }
        }

        await engine.syncNow()
        try await Task.sleep(for: .milliseconds(200))

        // Run 1 pushes (1 confirm + 1 completion); the two overlapping requests add exactly one
        // follow-up run (1 completion) that finds nothing to push.
        #expect(pushes() == ["POST transactions"])
        #expect(clock.calls.withLock { $0 } == 3)
    }
}
```

- [ ] **Step 3: Run to see them fail**

Run: `xcodebuild test … -only-testing:GerFinTests/SyncEnginePushTests -only-testing:GerFinTests/StubAPIClientTests -quiet`
Expected: build failure — `cannot find 'SyncEngine' in scope`.

- [ ] **Step 4: Implement status and network monitoring**

`GerFin/Core/Sync/SyncStatus.swift`:

```swift
import Foundation
import Observation

/// What the sync banner shows.
@MainActor
@Observable
final class SyncStatus {
    enum Phase: Equatable {
        case idle
        case syncing
        case offline
        case needsSignIn
        case error(String)
    }

    var phase: Phase = .idle
    var lastSyncedAt: Date?
    var pendingCount = 0
    var failedCount = 0
}
```

`GerFin/Core/Sync/NetworkMonitor.swift`:

```swift
import Foundation
import Network

@MainActor
protocol NetworkMonitoring: AnyObject {
    var isOnline: Bool { get }
    /// Called on the main actor when connectivity changes.
    var onChange: (Bool) -> Void { get set }
}

/// Live connectivity from `NWPathMonitor`.
@MainActor
final class NetworkMonitor: NetworkMonitoring {
    private(set) var isOnline = true
    var onChange: (Bool) -> Void = { _ in }
    private let monitor = NWPathMonitor()

    init() {
        monitor.pathUpdateHandler = { [weak self] path in
            let online = path.status == .satisfied
            Task { @MainActor in self?.update(online) }
        }
        monitor.start(queue: DispatchQueue(label: "com.gerfin.app.network"))
    }

    deinit {
        monitor.cancel()
    }

    private func update(_ online: Bool) {
        guard online != isOnline else { return }
        isOnline = online
        onChange(online)
    }
}

/// Fixed connectivity for tests and the UI-test stub launch.
@MainActor
final class FixedNetworkMonitor: NetworkMonitoring {
    var isOnline: Bool {
        didSet { if isOnline != oldValue { onChange(isOnline) } }
    }
    var onChange: (Bool) -> Void = { _ in }

    init(isOnline: Bool) {
        self.isOnline = isOnline
    }
}
```

- [ ] **Step 5: Implement the engine (push part)**

`GerFin/Core/Sync/SyncEngine.swift`:

```swift
import Foundation

/// Pushes queued changes and pulls server changes (design §6). Main actor, same context as the
/// writer: a change is marked sent (`attempts += 1`, saved) before its request, so an edit made
/// while it is in flight is queued separately instead of merged into it.
@MainActor
final class SyncEngine {
    static let blockedMessage = String(localized: "sync.blocked")
    /// Rejections that need the user (retry or discard) rather than another attempt.
    private static let rejectedStatuses: Set<Int> = [400, 403, 404, 409, 422]
    private static let firstBackoff: Duration = .seconds(2)
    private static let maxBackoff: Duration = .seconds(300)

    let status: SyncStatus
    private let store: LocalStore
    private let api: any APIClient
    private let network: any NetworkMonitoring
    private let now: () -> Date
    private let sleep: @Sendable (Duration) async throws -> Void
    private var current: Task<Void, Never>?
    private var followUpRequested = false
    private var scheduled: Task<Void, Never>?
    private(set) var backoff: Duration = .zero

    init(store: LocalStore, api: any APIClient, network: any NetworkMonitoring, status: SyncStatus = SyncStatus(),
         now: @escaping () -> Date = Date.init,
         sleep: @escaping @Sendable (Duration) async throws -> Void = { try await Task.sleep(for: $0) }) {
        self.store = store
        self.api = api
        self.network = network
        self.status = status
        self.now = now
        self.sleep = sleep
    }

    /// Syncs after `delay`; a newer request replaces a pending delayed one.
    func requestSync(after delay: Duration = .zero) {
        scheduled?.cancel()
        scheduled = Task { [sleep] in
            if delay > .zero {
                do { try await sleep(delay) } catch { return }
            }
            await self.syncNow()
        }
    }

    /// Runs a sync. If one is already running, waits for it and guarantees exactly one more run
    /// after it, however many requests arrive meanwhile.
    func syncNow() async {
        if let current {
            followUpRequested = true
            await current.value
            return
        }
        let run = Task { await self.runUntilSettled() }
        current = run
        await run.value
    }

    func refreshCounts() {
        do {
            let changes = try store.changes()
            status.pendingCount = changes.filter { $0.changeStatus == .queued }.count
            status.failedCount = changes.filter { $0.changeStatus == .failed }.count
            status.lastSyncedAt = try store.state().lastSyncedAt
        } catch {
            status.phase = .error(String(localized: "errors.unexpected"))
        }
    }

    private func runUntilSettled() async {
        repeat {
            followUpRequested = false
            await runOnce()
        } while followUpRequested
        current = nil
    }

    private func runOnce() async {
        guard network.isOnline else {
            status.phase = .offline
            refreshCounts()
            return
        }
        status.phase = .syncing
        do {
            try await pushQueuedChanges()
            try await pullAndRefresh()
            try store.state().lastSyncedAt = now()
            try store.save()
            status.phase = .idle
            backoff = .zero
        } catch APIError.unauthorized {
            status.phase = .needsSignIn
        } catch let error as APIError where error.isRetryable {
            status.phase = network.isOnline ? .error(error.userMessage) : .offline
            scheduleRetry()
        } catch let error as APIError {
            status.phase = .error(error.userMessage)
        } catch {
            status.phase = .error(String(localized: "errors.unexpected"))
        }
        refreshCounts()
    }

    /// Task 9 replaces this with the change-feed pull and the rates refresh.
    private func pullAndRefresh() async throws {}

    private func scheduleRetry() {
        backoff = backoff == .zero ? Self.firstBackoff : min(backoff * 2, Self.maxBackoff)
        requestSync(after: backoff)
    }

    // MARK: Push

    private func pushQueuedChanges() async throws {
        for change in try store.changes(status: .queued) {
            // Earlier iterations may have deleted (410) or failed (blocked) this change.
            guard change.modelContext != nil, change.changeStatus == .queued else { continue }
            if try isBlocked(change) {
                try markFailed(change, message: Self.blockedMessage)
                continue
            }
            change.attempts += 1
            try store.save()
            let request = try pushRequest(for: change)
            do {
                let reply = try await api.send(Endpoints.push(request.method, request.path, body: request.body))
                try applyAccepted(change, reply: reply)
            } catch APIError.server(status: 410, _) {
                try applyGone(change)
            } catch APIError.server(let status, let message) where Self.rejectedStatuses.contains(status) {
                try markFailed(change, message: message)
            }
        }
    }

    private func pushRequest(for change: PendingChange) throws -> (method: HTTPMethod, path: String, body: JSONValue?) {
        let body = try change.payloadValue()
        let target = change.changeTarget
        switch (target, change.changeKind) {
        case (.transfer, _): return (.post, "transfers", body)
        case (.userSettings, _): return (.patch, SyncEntity.userSettings.path, body)
        case (_, .create): return (.post, target.entity.path, body)
        case (_, .update): return (.patch, "\(target.entity.path)/\(change.rowId)", body)
        case (_, .delete): return (.delete, "\(target.entity.path)/\(change.rowId)", nil)
        }
    }

    private func relatedChanges(_ change: PendingChange) throws -> [PendingChange] {
        try change.rowIds.flatMap { try store.changes(forRow: $0) }
    }

    private func isBlocked(_ change: PendingChange) throws -> Bool {
        try relatedChanges(change).contains { $0.seq < change.seq && $0.changeStatus == .failed }
    }

    private func applyAccepted(_ change: PendingChange, reply: JSONValue) throws {
        let entity = change.changeTarget.entity
        let rowIds = change.rowIds
        let kind = change.changeKind
        let isTransfer = change.changeTarget == .transfer
        let confirmedAt = now()
        store.context.delete(change)
        try store.save()

        switch kind {
        case .delete:
            for id in rowIds {
                guard let record = try store.record(entity, id: id) else { continue }
                // A transaction stays (hidden) until a later pull settles its balance effect.
                if entity == .transaction { record.confirmedAt = confirmedAt } else { store.context.delete(record) }
            }
        case .create, .update:
            let rows = isTransfer ? [reply["sourceTransaction"], reply["destinationTransaction"]].compactMap { $0 } : [reply]
            for value in rows {
                let row = try entity.storedRow(from: value)
                guard let record = try store.record(entity, id: row.id) else { continue }
                record.serverJSON = row.json
                record.confirmedAt = confirmedAt
                // A newer local edit is still queued: keep it as the current version.
                if try !store.hasChanges(forRow: row.id) { record.apply(row) }
            }
        }
        try store.save()
    }

    private func applyGone(_ change: PendingChange) throws {
        let entity = change.changeTarget.entity
        for id in change.rowIds {
            for related in try store.changes(forRow: id) { store.context.delete(related) }
            if let record = try store.record(entity, id: id) { store.context.delete(record) }
        }
        try store.save()
    }

    private func markFailed(_ change: PendingChange, message: String) throws {
        change.changeStatus = .failed
        change.lastError = message
        for later in try relatedChanges(change) where later.seq > change.seq && later.changeStatus == .queued {
            later.changeStatus = .failed
            later.lastError = Self.blockedMessage
        }
        try store.save()
    }
}
```

- [ ] **Step 6: Run the tests**

Run: `xcodebuild test … -only-testing:GerFinTests/SyncEnginePushTests -only-testing:GerFinTests/StubAPIClientTests -quiet`
Expected: PASS (11 + 6 tests). Then the full unit suite: `-only-testing:GerFinTests` → PASS.

- [ ] **Step 7: Commit**

```bash
git add GerFin/Core/Sync GerFin/Core/Network/StubAPIClient.swift GerFinTests/SyncEnginePushTests.swift GerFinTests/StubAPIClientTests.swift
git commit -m "feat(sync): push queued changes with single-flight runs"
```

---
### Task 9: Sync engine — pull, rates, balance settling

**Files:**
- Modify: `GerFin/Core/Sync/SyncEngine.swift` (replace `pullAndRefresh`)
- Modify: `GerFinTests/SyncEnginePushTests.swift` (default feed replies; follow-up assertion)
- Test: `GerFinTests/SyncEnginePullTests.swift`

**Interfaces:**
- Consumes: `SyncChanges.storedRows()`, `Endpoints.syncChanges/exchangeRates`, `EntityRecord` balance fields (Tasks 1–8).
- Produces: a complete run = push → pull every page (`cursor` saved per page; `409` resets to `0` once) → settle balances → rates → `lastSyncedAt`. Settling clears `balancePending` (and deletes confirmed-deleted transactions) for records with no changes and `confirmedAt` before the pull started.

- [ ] **Step 1: Keep the push tests green under a full run**

In `GerFinTests/SyncEnginePushTests.swift`:
- at the end of `init()`, add default replies:

```swift
        api.setReply(.json(Self.emptyFeed), for: "sync/changes")
        api.setReply(.json("[]"), for: "currencies/rates")
```

  and add `static let emptyFeed = #"{"changes":{"accounts":[],"categories":[],"transactions":[],"budgets":[],"recurringTransactions":[],"userSettings":[]},"deleted":[],"cursor":0,"hasMore":false}"#` to the struct;
- change `pushes()` to ignore the pull: `api.requests.filter { $0.path != "sync/changes" && $0.path != "currencies/rates" }.map { … }`;
- in `overlappingRequestsRunExactlyOneFollowUp`, replace `#expect(clock.calls.withLock { $0 } == 3)` with
  `#expect(api.requests.filter { $0.path == "sync/changes" }.count == 2)` (one pull per run: the run plus exactly one follow-up), and delete the `Clock` helper and the `now:` argument if nothing else uses them;
- in `requestBodiesUseMethodsAndPaths`, replace the last expectation (and its comment) with
  `#expect(try store.record(.transaction, id: "t1") == nil)` — the full run's pull now settles the confirmed delete and purges the hidden record.

- [ ] **Step 2: Write the failing pull tests**

`GerFinTests/SyncEnginePullTests.swift`:

```swift
import Foundation
import Testing
@testable import GerFin

@MainActor
struct SyncEnginePullTests {
    let api = StubAPIClient(replies: [:])
    let store: LocalStore
    let writer: ChangeWriter
    let engine: SyncEngine

    init() throws {
        store = try Fixtures.store()
        writer = ChangeWriter(store: store)
        engine = SyncEngine(store: store, api: api, network: FixedNetworkMonitor(isOnline: true),
                            sleep: { _ in throw CancellationError() })
        api.setReply(.json(#"[{"baseCurrency":"USD","targetCurrency":"VND","rate":25000},{"baseCurrency":"USD","targetCurrency":"EUR","rate":0.9}]"#),
                     for: "currencies/rates")
    }

    static func page(accounts: [AccountDTO] = [], transactions: [TransactionDTO] = [],
                     deleted: [(String, String)] = [], cursor: Int64, hasMore: Bool = false) throws -> StubAPIClient.Reply {
        let encoder = JSONCoding.makeEncoder()
        func list(_ rows: [some Encodable]) throws -> String {
            "[" + (try rows.map { String(decoding: try encoder.encode($0), as: UTF8.self) }).joined(separator: ",") + "]"
        }
        let accountsJSON = try list(accounts)
        let transactionsJSON = try list(transactions)
        let deletedJSON = deleted.map { #"{"entity":"\#($0.0)","id":"\#($0.1)"}"# }.joined(separator: ",")
        return .json(#"{"changes":{"accounts":\#(accountsJSON),"categories":[],"transactions":\#(transactionsJSON),"budgets":[],"recurringTransactions":[],"userSettings":[]},"deleted":[\#(deletedJSON)],"cursor":\#(cursor),"hasMore":\#(hasMore)}"#)
    }

    @Test func pullsEveryPageAndSavesTheCursor() async throws {
        api.setReplies([
            try Self.page(accounts: [Fixtures.account("a1")], cursor: 5, hasMore: true),
            try Self.page(transactions: [Fixtures.transaction("t1")], cursor: 9),
        ], for: "sync/changes")

        await engine.syncNow()

        #expect(try store.record(.account, id: "a1")?.serverJSON != nil)
        #expect(try store.record(.transaction, id: "t1") != nil)
        #expect(try store.state().cursor == 9)
        #expect(try store.rates() == ["VND": 25_000, "EUR": 0.9])
        #expect(engine.status.phase == .idle)
        #expect(api.requests.filter { $0.path == "sync/changes" }.count == 2)
    }

    @Test func pullDoesNotOverwriteRowsWithLocalChanges() async throws {
        try Fixtures.seed(store, [Fixtures.account("a1")])
        var local = Fixtures.account("a1")
        local.name = "Mine"
        try writer.update(local, changes: .object(["name": .string("Mine")]))
        // The push is rejected, so the edit stays as a failed local change while the pull runs.
        api.setReply(.failure(.server(status: 422, message: "nope")), for: "PATCH accounts/a1")
        var server = Fixtures.account("a1")
        server.name = "Theirs"
        api.setReply(try Self.page(accounts: [server], cursor: 3), for: "sync/changes")

        await engine.syncNow()

        let record = try #require(try store.record(.account, id: "a1"))
        #expect(try record.decoded(AccountDTO.self).name == "Mine")
        #expect(try JSONCoding.makeDecoder().decode(AccountDTO.self, from: try #require(record.serverJSON)).name == "Theirs")
    }

    @Test func deletedRefsRemoveUnchangedRecords() async throws {
        try Fixtures.seed(store, [Fixtures.account("a1"), Fixtures.account("a2")])
        var edited = Fixtures.account("a2")
        edited.name = "keep"
        try writer.update(edited, changes: .object(["name": .string("keep")]))
        try #require(try store.changes().first).changeStatus = .failed
        try store.save()
        api.setReply(try Self.page(deleted: [("account", "a1"), ("account", "a2")], cursor: 4), for: "sync/changes")

        await engine.syncNow()

        #expect(try store.record(.account, id: "a1") == nil)
        #expect(try store.record(.account, id: "a2") != nil)
    }

    @Test func cursorAheadOfServerRestartsFromZero() async throws {
        try store.state().cursor = 99
        try store.save()
        api.setReplies([.failure(.server(status: 409, message: "cursor is ahead")),
                        try Self.page(accounts: [Fixtures.account("a1")], cursor: 3)], for: "sync/changes")

        await engine.syncNow()

        #expect(try store.state().cursor == 3)
        #expect(try store.record(.account, id: "a1") != nil)
        #expect(engine.status.phase == .idle)
    }

    @Test func failedPageKeepsCursorOfLastAppliedPage() async throws {
        api.setReplies([
            try Self.page(accounts: [Fixtures.account("a1")], cursor: 5, hasMore: true),
            .failure(.network(.networkConnectionLost)),
        ], for: "sync/changes")

        await engine.syncNow()

        #expect(try store.state().cursor == 5)
        #expect(try store.record(.account, id: "a1") != nil)
        #expect(try store.state().lastSyncedAt == nil)
        #expect(engine.backoff == .seconds(2))
    }

    @Test func confirmedTransactionSettlesAfterTheNextFullPull() async throws {
        try writer.create(Fixtures.transaction("t1", amount: -100), body: .object([:]))
        api.setReply(.json(String(decoding: try JSONCoding.makeEncoder().encode(Fixtures.transaction("t1", amount: -100)),
                                  as: UTF8.self)), for: "POST transactions")
        api.setReply(try Self.page(accounts: [Fixtures.account("acc-1", balance: 999_900)], cursor: 2), for: "sync/changes")

        await engine.syncNow()

        let record = try #require(try store.record(.transaction, id: "t1"))
        #expect(record.balancePending == false)
        #expect(record.balanceBase == nil)
    }

    @Test func confirmedDeleteIsPurgedAfterSettling() async throws {
        try Fixtures.seed(store, [Fixtures.transaction("t1")])
        try writer.delete(.transaction, id: "t1")
        api.setReply(.json(#"{"message":"deleted"}"#), for: "DELETE transactions/t1")
        api.setReply(try Self.page(cursor: 1), for: "sync/changes")

        await engine.syncNow()

        #expect(try store.record(.transaction, id: "t1") == nil)
    }

    @Test func unconfirmedChangeStaysPending() async throws {
        try writer.create(Fixtures.transaction("t1"), body: .object([:]))
        api.setReply(.failure(.server(status: 422, message: "bad")), for: "POST transactions")
        api.setReply(try Self.page(cursor: 1), for: "sync/changes")

        await engine.syncNow()

        #expect(try #require(try store.record(.transaction, id: "t1")).balancePending)
    }

    @Test func pullClearsLocalDeletionFlagWhenServerRowReturns() async throws {
        try Fixtures.seed(store, [Fixtures.account("a1")])
        try #require(try store.record(.account, id: "a1")).deletedLocally = true
        try store.save()
        api.setReply(try Self.page(accounts: [Fixtures.account("a1")], cursor: 1), for: "sync/changes")

        await engine.syncNow()

        #expect(try #require(try store.record(.account, id: "a1")).deletedLocally == false)
    }
}
```

- [ ] **Step 3: Run to see them fail**

Run: `xcodebuild test … -only-testing:GerFinTests/SyncEnginePullTests -quiet`
Expected: FAIL — rows are not stored and `cursor` stays `0` (pull is a no-op).

- [ ] **Step 4: Implement pull, settling and rates**

In `GerFin/Core/Sync/SyncEngine.swift` replace `private func pullAndRefresh() async throws {}` with:

```swift
    private func pullAndRefresh() async throws {
        let startedAt = now()
        try await pullChanges()
        try settleBalances(confirmedBefore: startedAt)
        try await refreshRates()
    }

    // MARK: Pull

    private func pullChanges() async throws {
        var restarted = false
        while true {
            let cursor = try store.state().cursor
            let page: SyncChanges
            do {
                page = try await api.send(Endpoints.syncChanges(cursor: cursor))
            } catch APIError.server(status: 409, _) where !restarted {
                // The server database was reset or restored: pull everything again.
                restarted = true
                try store.state().cursor = 0
                try store.save()
                continue
            }
            try apply(page)
            try store.state().cursor = page.cursor
            try store.save()
            if !page.hasMore { return }
        }
    }

    private func apply(_ page: SyncChanges) throws {
        for (entity, row) in try page.storedRows() {
            if let record = try store.record(entity, id: row.id) {
                record.serverJSON = row.json
                // Local intent wins until its push resolves.
                guard try !store.hasChanges(forRow: row.id) else { continue }
                record.apply(row)
                record.deletedLocally = false
            } else {
                store.context.insert(EntityRecord(table: entity, stored: row, confirmed: true))
            }
        }
        for ref in page.deleted {
            guard let entity = SyncEntity(rawValue: ref.entity),
                  let record = try store.record(entity, id: ref.id),
                  try !store.hasChanges(forRow: ref.id) else { continue }
            store.context.delete(record)
        }
    }

    /// After a complete pull that started at `start`, the pulled account balances include every
    /// transaction push confirmed before `start`, so those no longer add a pending effect.
    private func settleBalances(confirmedBefore start: Date) throws {
        for record in try store.records(.transaction, includeDeleted: true) where record.balancePending {
            guard let confirmedAt = record.confirmedAt, confirmedAt <= start,
                  try !store.hasChanges(forRow: record.rowId) else { continue }
            if record.deletedLocally {
                store.context.delete(record)
            } else {
                record.balancePending = false
                record.balanceBase = nil
            }
        }
        try store.save()
    }

    private func refreshRates() async throws {
        var rates: [String: Double] = [:]
        for row in try await api.send(Endpoints.exchangeRates()) where row.baseCurrency == "USD" {
            if rates[row.targetCurrency] == nil { rates[row.targetCurrency] = row.rate }
        }
        try store.setRates(rates)
        try store.save()
    }
```

- [ ] **Step 5: Run the tests**

Run: `xcodebuild test … -only-testing:GerFinTests/SyncEnginePullTests -only-testing:GerFinTests/SyncEnginePushTests -quiet`
Expected: PASS. Then `-only-testing:GerFinTests` → PASS.

- [ ] **Step 6: Commit**

```bash
git add GerFin/Core/Sync/SyncEngine.swift GerFinTests/SyncEnginePullTests.swift GerFinTests/SyncEnginePushTests.swift
git commit -m "feat(sync): pull the change feed and settle pending balances"
```

---
### Task 10: Dashboard figures

**Files:**
- Create: `GerFin/Features/Dashboard/CurrencyConverter.swift`
- Create: `GerFin/Features/Dashboard/DashboardFigures.swift`
- Test: `GerFinTests/DashboardFiguresTests.swift`

**Interfaces:**
- Consumes: DTOs (Task 1), `PendingEffect` (Task 4).
- Produces:
  - `struct CurrencyConverter: Sendable { let rates: [String: Double]; func convert(_:from:to:) -> Double? }`.
  - `struct Figure: Equatable, Sendable { var amount: Double; var isApproximate: Bool }`.
  - `struct CashFlowFigure: Equatable, Sendable { var income; var expense /* negative */; var isApproximate; var net }`.
  - `struct BudgetLeftFigure: Equatable, Sendable { let remaining: Double; let total: Double; let currency: String; let isApproximate: Bool }`.
  - `struct DashboardFigures` — `init(accounts: [AccountDTO], baseCurrency: String, rates: [String: Double])`; `netWorth(pending:) -> Figure`; `cashFlow(_:from:through:) -> CashFlowFigure`; `static overallBudget(in:now:) -> BudgetDTO?`; `static periodEnd(of:) -> Date` (exclusive); `budgetLeft(_:transactions:) -> BudgetLeftFigure`; `converter: CurrencyConverter`; `accountsById: [String: AccountDTO]`.

- [ ] **Step 1: Write the failing tests**

`GerFinTests/DashboardFiguresTests.swift`:

```swift
import Foundation
import Testing
@testable import GerFin

@MainActor
struct DashboardFiguresTests {
    let rates = ["VND": 25_000.0, "EUR": 0.5]

    private func figures(_ accounts: [AccountDTO], base: String = "VND") -> DashboardFigures {
        DashboardFigures(accounts: accounts, baseCurrency: base, rates: rates)
    }

    @Test func converterUsesUSDBasedRates() {
        let converter = CurrencyConverter(rates: rates)
        #expect(converter.convert(10, from: "USD", to: "VND") == 250_000)
        #expect(converter.convert(250_000, from: "VND", to: "USD") == 10)
        #expect(converter.convert(1, from: "EUR", to: "VND") == 50_000)
        #expect(converter.convert(5, from: "JPY", to: "VND") == nil)
        #expect(converter.convert(5, from: "JPY", to: "JPY") == 5)
    }

    @Test func netWorthSumsActiveAccountsInBaseCurrency() {
        let result = figures([
            Fixtures.account("vnd", currency: "VND", balance: 1_000_000),
            Fixtures.account("usd", currency: "USD", balance: 100),
            Fixtures.account("closed", currency: "VND", balance: 9_999_999, isActive: false),
        ]).netWorth(pending: [])

        #expect(result == Figure(amount: 3_500_000, isApproximate: false))
    }

    @Test func netWorthMissingRateIsApproximate() {
        let result = figures([Fixtures.account("vnd", balance: 1_000), Fixtures.account("jpy", currency: "JPY", balance: 5)])
            .netWorth(pending: [])
        #expect(result == Figure(amount: 1_000, isApproximate: true))
    }

    @Test func netWorthAddsPendingCreateUpdateAndDelete() {
        let accounts = [Fixtures.account("acc-1", balance: 1_000_000), Fixtures.account("closed", isActive: false)]
        let created = Fixtures.transaction("new", amount: -100)
        let updatedBase = Fixtures.transaction("upd", amount: -100)
        var updated = updatedBase
        updated.amount = -300
        let deleted = Fixtures.transaction("del", amount: -50)
        let onClosedAccount = Fixtures.transaction("closed-tx", amount: -7, account: "closed")
        let onUnknownAccount = Fixtures.transaction("ghost", amount: -9, account: "gone")

        let result = figures(accounts).netWorth(pending: [
            PendingEffect(current: created, base: nil),
            PendingEffect(current: updated, base: updatedBase),
            PendingEffect(current: nil, base: deleted),
            PendingEffect(current: onClosedAccount, base: nil),
            PendingEffect(current: onUnknownAccount, base: nil),
        ])

        // 1,000,000 − 100 − 200 + 50; closed and deleted accounts are not part of net worth.
        #expect(result == Figure(amount: 999_750, isApproximate: false))
    }

    @Test func cashFlowCountsIncomeAndExpenseWithoutTransfers() {
        let start = Fixtures.date("2026-10-01T00:00:00Z")
        let end = Fixtures.date("2026-10-09T12:00:00Z")
        let result = figures([Fixtures.account("acc-1"), Fixtures.account("usd", currency: "USD")]).cashFlow([
            Fixtures.transaction("salary", amount: 8_000_000, date: "2026-10-05T00:00:00Z"),
            Fixtures.transaction("food", amount: -200_000, date: "2026-10-06T00:00:00Z"),
            Fixtures.transaction("usd", amount: -2, account: "usd", date: "2026-10-07T00:00:00Z"),
            Fixtures.transaction("leg", amount: -500_000, date: "2026-10-07T00:00:00Z", relatedId: "other"),
            Fixtures.transaction("sept", amount: -1, date: "2026-09-30T23:00:00Z"),
            Fixtures.transaction("later", amount: -1, date: "2026-10-09T13:00:00Z"),
        ], from: start, through: end)

        #expect(result == CashFlowFigure(income: 8_000_000, expense: -250_000, isApproximate: false))
        #expect(result.net == 7_750_000)
    }

    @Test func transactionOnUnknownAccountMakesCashFlowApproximate() {
        let result = figures([Fixtures.account("acc-1")]).cashFlow([
            Fixtures.transaction("ok", amount: -100, date: "2026-10-05T00:00:00Z"),
            Fixtures.transaction("orphan", amount: -999, account: "deleted-account", date: "2026-10-05T00:00:00Z"),
        ], from: Fixtures.date("2026-10-01T00:00:00Z"), through: Fixtures.date("2026-10-31T00:00:00Z"))

        #expect(result == CashFlowFigure(income: 0, expense: -100, isApproximate: true))
    }

    @Test func overallBudgetIsTheActiveMonthlyOneForToday() {
        var inactive = Fixtures.budget("inactive")
        inactive.isActive = false
        let budgets = [
            Fixtures.budget("category", categoryId: "food"),
            inactive,
            Fixtures.budget("september", start: "2026-09-01T00:00:00Z", end: "2026-09-30T00:00:00Z"),
            Fixtures.budget("october"),
        ]

        #expect(DashboardFigures.overallBudget(in: budgets, now: Fixtures.date("2026-10-31T22:00:00Z"))?.id == "october")
        #expect(DashboardFigures.overallBudget(in: budgets, now: Fixtures.date("2026-11-01T00:00:00Z")) == nil)
    }

    @Test func budgetLeftSubtractsExpensesInItsPeriod() {
        let budget = Fixtures.budget(amount: 5_000_000, carriedOver: 1_000_000)
        let result = figures([Fixtures.account("acc-1"), Fixtures.account("usd", currency: "USD")]).budgetLeft(budget, transactions: [
            Fixtures.transaction("a", amount: -1_000_000, date: "2026-10-02T00:00:00Z"),
            Fixtures.transaction("usd", amount: -4, account: "usd", date: "2026-10-03T00:00:00Z"),
            Fixtures.transaction("last-day", amount: -500_000, date: "2026-10-31T23:00:00Z"),
            Fixtures.transaction("income", amount: 9_000_000, date: "2026-10-04T00:00:00Z"),
            Fixtures.transaction("leg", amount: -700_000, date: "2026-10-04T00:00:00Z", relatedId: "x"),
            Fixtures.transaction("november", amount: -1, date: "2026-11-01T00:00:00Z"),
        ])

        #expect(result == BudgetLeftFigure(remaining: 4_400_000, total: 6_000_000, currency: "VND", isApproximate: false))
    }
}
```

- [ ] **Step 2: Run to see them fail**

Run: `xcodebuild test … -only-testing:GerFinTests/DashboardFiguresTests -quiet`
Expected: build failure — `cannot find 'DashboardFigures' in scope`.

- [ ] **Step 3: Implement**

`GerFin/Features/Dashboard/CurrencyConverter.swift`:

```swift
import Foundation

/// USD-based conversion, the same formula as the API (`amount / rate[from] × rate[to]`).
struct CurrencyConverter: Sendable {
    let rates: [String: Double]

    func convert(_ amount: Double, from: String, to: String) -> Double? {
        if from == to { return amount }
        var usd = amount
        if from != "USD" {
            guard let rate = rates[from], rate != 0 else { return nil }
            usd = amount / rate
        }
        if to == "USD" { return usd }
        guard let rate = rates[to] else { return nil }
        return usd * rate
    }
}
```

`GerFin/Features/Dashboard/DashboardFigures.swift`:

```swift
import Foundation

/// A computed total; approximate when some amount could not be converted or attributed.
struct Figure: Equatable, Sendable {
    var amount: Double = 0
    var isApproximate = false
}

struct CashFlowFigure: Equatable, Sendable {
    var income: Double = 0
    /// Negative, like the API's cash flow.
    var expense: Double = 0
    var isApproximate = false

    var net: Double { income + expense }
}

struct BudgetLeftFigure: Equatable, Sendable {
    let remaining: Double
    /// `amount + carriedOver`.
    let total: Double
    let currency: String
    let isApproximate: Bool
}

/// Dashboard totals from synced rows with the API's formulas (design §7).
struct DashboardFigures {
    let accountsById: [String: AccountDTO]
    let baseCurrency: String
    let converter: CurrencyConverter

    init(accounts: [AccountDTO], baseCurrency: String, rates: [String: Double]) {
        accountsById = Dictionary(accounts.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        self.baseCurrency = baseCurrency
        converter = CurrencyConverter(rates: rates)
    }

    /// Σ active account balances plus the effect of transaction changes the pulled balances do not
    /// include yet (design §7.1). Transactions on inactive or deleted accounts do not count, as on the server.
    func netWorth(pending: [PendingEffect]) -> Figure {
        var figure = Figure()
        for account in accountsById.values where account.isActive {
            add(account.balance, from: account.currency, to: &figure)
        }
        for effect in pending {
            if let current = effect.current { addBalanceEffect(of: current, sign: 1, to: &figure) }
            if let base = effect.base { addBalanceEffect(of: base, sign: -1, to: &figure) }
        }
        return figure
    }

    /// Non-transfer income and expense with `start <= date <= end`, in the base currency.
    func cashFlow(_ transactions: [TransactionDTO], from start: Date, through end: Date) -> CashFlowFigure {
        var figure = CashFlowFigure()
        for tx in transactions where !tx.isTransferLeg && tx.transactionDate >= start && tx.transactionDate <= end {
            guard let currency = accountsById[tx.accountId]?.currency,
                  let amount = converter.convert(tx.amount, from: currency, to: baseCurrency) else {
                figure.isApproximate = true
                continue
            }
            switch tx.type {
            case .income: figure.income += amount
            case .expense: figure.expense += amount
            }
        }
        return figure
    }

    /// The active overall (no category) monthly budget whose period contains `now`.
    static func overallBudget(in budgets: [BudgetDTO], now: Date) -> BudgetDTO? {
        budgets.first {
            $0.categoryId == nil && $0.periodType == "monthly" && $0.isActive
                && $0.periodStart <= now && now < periodEnd(of: $0)
        }
    }

    /// Exclusive end: the API stores the last day of the period as a UTC date.
    static func periodEnd(of budget: BudgetDTO) -> Date {
        budget.periodEnd.addingTimeInterval(24 * 60 * 60)
    }

    /// `amount + carriedOver − spent`, where spent is the magnitude of non-transfer expenses in the
    /// period, in the budget's currency (the API's `computeSpent`).
    func budgetLeft(_ budget: BudgetDTO, transactions: [TransactionDTO]) -> BudgetLeftFigure {
        let end = Self.periodEnd(of: budget)
        var spent = 0.0
        var approximate = false
        for tx in transactions where tx.type == .expense && !tx.isTransferLeg
            && tx.transactionDate >= budget.periodStart && tx.transactionDate < end {
            guard let currency = accountsById[tx.accountId]?.currency,
                  let amount = converter.convert(abs(tx.amount), from: currency, to: budget.currency) else {
                approximate = true
                continue
            }
            spent += amount
        }
        let total = budget.amount + budget.carriedOver
        return BudgetLeftFigure(remaining: total - spent, total: total, currency: budget.currency, isApproximate: approximate)
    }

    private func addBalanceEffect(of tx: TransactionDTO, sign: Double, to figure: inout Figure) {
        guard let account = accountsById[tx.accountId], account.isActive else { return }
        add(sign * tx.amount, from: account.currency, to: &figure)
    }

    private func add(_ amount: Double, from currency: String, to figure: inout Figure) {
        if let converted = converter.convert(amount, from: currency, to: baseCurrency) {
            figure.amount += converted
        } else {
            figure.isApproximate = true
        }
    }
}
```

- [ ] **Step 4: Run the tests**

Run: `xcodebuild test … -only-testing:GerFinTests/DashboardFiguresTests -quiet`
Expected: PASS (8 tests).

- [ ] **Step 5: Commit**

```bash
git add GerFin/Features/Dashboard/CurrencyConverter.swift GerFin/Features/Dashboard/DashboardFigures.swift GerFinTests/DashboardFiguresTests.swift
git commit -m "feat(dashboard): compute net worth, cash flow and budget locally"
```

---
### Task 11: Spending insights

**Files:**
- Create: `GerFin/Features/Dashboard/SpendingInsights.swift`
- Test: `GerFinTests/SpendingInsightsTests.swift`

**Interfaces:**
- Consumes: `TransactionDTO`, `AccountDTO`, `CurrencyConverter` (Tasks 1, 10).
- Produces: `struct SpendingInsights: Equatable, Sendable` with nested `Month { start, total, isCurrent }`, `Mover { category, change }`, `Projection { total, lastMonthTotal, budget: Double? }`; properties `monthToDate`, `sameDaysLastMonth`, `months` (6, oldest first), `movers` (≤ 3), `projection: Projection?`, `isApproximate`; computed `changeRatio: Double?`, `averageOfFullMonths: Double`; constants `monthsShown = 6`, `firstProjectedDay = 6`, `moverCount = 3`; `static func make(transactions:categoryNames:accounts:baseCurrency:converter:overallBudget:now:calendar:) -> SpendingInsights`.

- [ ] **Step 1: Write the failing tests**

`GerFinTests/SpendingInsightsTests.swift`:

```swift
import Foundation
import Testing
@testable import GerFin

@MainActor
struct SpendingInsightsTests {
    let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }()
    let accounts = ["acc-1": Fixtures.account("acc-1"), "usd": Fixtures.account("usd", currency: "USD")]
    let names = ["food": "Food", "coffee": "Coffee", "rent": "Rent"]

    private func insights(_ transactions: [TransactionDTO], now: String, budget: Double? = nil) -> SpendingInsights {
        SpendingInsights.make(transactions: transactions, categoryNames: names, accounts: accounts, baseCurrency: "VND",
                              converter: CurrencyConverter(rates: ["VND": 25_000]), overallBudget: budget,
                              now: Fixtures.date(now), calendar: calendar)
    }

    private func spend(_ id: String, _ amount: Double, _ category: String, _ date: String, account: String = "acc-1",
                       relatedId: String? = nil) -> TransactionDTO {
        Fixtures.transaction(id, amount: -amount, account: account, category: category, date: date, relatedId: relatedId)
    }

    private var october: [TransactionDTO] {
        [
            spend("o1", 100, "food", "2026-10-02T09:00:00Z"),
            spend("o2", 50, "coffee", "2026-10-06T09:00:00Z"),
            spend("o3", 10, "food", "2026-10-07T23:00:00Z"),
            spend("future", 999, "food", "2026-10-08T09:00:00Z"),
            spend("leg", 1_000, "food", "2026-10-03T09:00:00Z", relatedId: "other"),
            Fixtures.transaction("salary", amount: 5_000, category: "food", date: "2026-10-03T09:00:00Z"),
            spend("s1", 200, "food", "2026-09-03T09:00:00Z"),
            spend("s2", 20, "coffee", "2026-09-07T09:00:00Z"),
            spend("s3", 500, "rent", "2026-09-20T09:00:00Z"),
            spend("a1", 300, "rent", "2026-08-10T09:00:00Z"),
        ]
    }

    @Test func comparesMonthToDateWithSameDaysLastMonth() {
        let result = insights(october, now: "2026-10-07T12:00:00Z")

        #expect(result.monthToDate == 160)
        #expect(result.sameDaysLastMonth == 220)
        #expect(result.changeRatio == (160.0 - 220.0) / 220.0)
        #expect(result.isApproximate == false)
    }

    @Test func sixMonthsOldestFirstWithAverageOfFullMonths() {
        let result = insights(october, now: "2026-10-07T12:00:00Z")

        #expect(result.months.map(\.total) == [0, 0, 0, 300, 720, 160])
        #expect(result.months.map(\.isCurrent) == [false, false, false, false, false, true])
        #expect(result.months.first?.start == Fixtures.date("2026-05-01T00:00:00Z"))
        #expect(result.averageOfFullMonths == 204)
    }

    @Test func topMoversCompareTheSameDayWindows() {
        let result = insights(october, now: "2026-10-07T12:00:00Z")

        #expect(result.movers == [SpendingInsights.Mover(category: "Food", change: -90),
                                  SpendingInsights.Mover(category: "Coffee", change: 30)])
    }

    @Test func projectionFromDaySix() {
        let result = insights(october, now: "2026-10-07T12:00:00Z", budget: 400)

        #expect(result.projection == SpendingInsights.Projection(total: 160.0 / 7 * 31, lastMonthTotal: 720, budget: 400))
        #expect(insights(october, now: "2026-10-05T12:00:00Z").projection == nil)
    }

    @Test func lastMonthWindowStopsAtItsLastDay() {
        let feb = [spend("f", 100, "food", "2026-02-28T09:00:00Z"), spend("m", 10, "food", "2026-03-30T09:00:00Z")]
        #expect(insights(feb, now: "2026-03-31T12:00:00Z").sameDaysLastMonth == 100)

        let sep = [spend("s", 70, "food", "2026-09-30T09:00:00Z")]
        #expect(insights(sep, now: "2026-10-31T12:00:00Z").sameDaysLastMonth == 70)
    }

    @Test func noRatioWhenLastMonthWasZero() {
        let result = insights([spend("o", 10, "food", "2026-10-02T09:00:00Z")], now: "2026-10-07T12:00:00Z")
        #expect(result.changeRatio == nil)
    }

    @Test func convertsAndFlagsUnknownAccounts() {
        let result = insights([
            spend("usd", 2, "food", "2026-10-02T09:00:00Z", account: "usd"),
            spend("ghost", 5, "food", "2026-10-02T09:00:00Z", account: "deleted"),
        ], now: "2026-10-07T12:00:00Z")

        #expect(result.monthToDate == 50_000)
        #expect(result.isApproximate)
    }
}
```

- [ ] **Step 2: Run to see them fail**

Run: `xcodebuild test … -only-testing:GerFinTests/SpendingInsightsTests -quiet`
Expected: build failure — `cannot find 'SpendingInsights' in scope`.

- [ ] **Step 3: Implement**

`GerFin/Features/Dashboard/SpendingInsights.swift`:

```swift
import Foundation

/// Expense trends computed on the device (design §7.2). Expenses only, transfer legs excluded,
/// magnitudes converted to the base currency at today's rate.
struct SpendingInsights: Equatable, Sendable {
    struct Month: Equatable, Sendable {
        let start: Date
        let total: Double
        let isCurrent: Bool
    }

    struct Mover: Equatable, Sendable {
        let category: String
        /// This month to date minus the same days last month.
        let change: Double
    }

    struct Projection: Equatable, Sendable {
        let total: Double
        let lastMonthTotal: Double
        let budget: Double?
    }

    static let monthsShown = 6
    static let firstProjectedDay = 6
    static let moverCount = 3

    let monthToDate: Double
    let sameDaysLastMonth: Double
    /// Oldest first; the last one is the current month to date.
    let months: [Month]
    let movers: [Mover]
    /// `nil` before day `firstProjectedDay` of the month.
    let projection: Projection?
    let isApproximate: Bool

    /// `nil` when last month's comparable spending was zero.
    var changeRatio: Double? {
        sameDaysLastMonth == 0 ? nil : (monthToDate - sameDaysLastMonth) / sameDaysLastMonth
    }

    var averageOfFullMonths: Double {
        let full = months.filter { !$0.isCurrent }
        return full.isEmpty ? 0 : full.map(\.total).reduce(0, +) / Double(full.count)
    }

    static func make(transactions: [TransactionDTO], categoryNames: [String: String], accounts: [String: AccountDTO],
                     baseCurrency: String, converter: CurrencyConverter, overallBudget: Double?,
                     now: Date, calendar: Calendar) -> SpendingInsights {
        var approximate = false
        let spends: [(date: Date, category: String, amount: Double)] = transactions.compactMap { tx in
            guard tx.type == .expense, !tx.isTransferLeg else { return nil }
            guard let currency = accounts[tx.accountId]?.currency,
                  let amount = converter.convert(abs(tx.amount), from: currency, to: baseCurrency) else {
                approximate = true
                return nil
            }
            return (tx.transactionDate, categoryNames[tx.categoryId] ?? String(localized: "dashboard.spending.uncategorized"), amount)
        }
        func total(_ range: Range<Date>) -> Double {
            spends.filter { range.contains($0.date) }.map(\.amount).reduce(0, +)
        }
        func byCategory(_ range: Range<Date>) -> [String: Double] {
            spends.filter { range.contains($0.date) }.reduce(into: [:]) { $0[$1.category, default: 0] += $1.amount }
        }

        // Gregorian month arithmetic on valid dates cannot fail.
        let monthStart = calendar.dateInterval(of: .month, for: now)!.start
        let lastMonthStart = calendar.date(byAdding: .month, value: -1, to: monthStart)!
        let day = calendar.component(.day, from: now)
        let daysInMonth = calendar.range(of: .day, in: .month, for: now)!.count
        let daysInLastMonth = calendar.range(of: .day, in: .month, for: lastMonthStart)!.count
        let current = monthStart..<calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now))!
        let comparable = lastMonthStart..<calendar.date(byAdding: .day, value: min(day, daysInLastMonth), to: lastMonthStart)!

        let months = (0..<monthsShown).reversed().map { back -> Month in
            let start = calendar.date(byAdding: .month, value: -back, to: monthStart)!
            let end = back == 0 ? current.upperBound : calendar.date(byAdding: .month, value: 1, to: start)!
            return Month(start: start, total: total(start..<end), isCurrent: back == 0)
        }

        let currentByCategory = byCategory(current)
        let lastByCategory = byCategory(comparable)
        let movers = Set(currentByCategory.keys).union(lastByCategory.keys)
            .map { Mover(category: $0, change: currentByCategory[$0, default: 0] - lastByCategory[$0, default: 0]) }
            .filter { $0.change != 0 }
            .sorted { abs($0.change) != abs($1.change) ? abs($0.change) > abs($1.change) : $0.category < $1.category }

        let monthToDate = total(current)
        let projection = day < firstProjectedDay ? nil : Projection(
            total: monthToDate / Double(day) * Double(daysInMonth),
            lastMonthTotal: months[monthsShown - 2].total,
            budget: overallBudget
        )

        return SpendingInsights(monthToDate: monthToDate, sameDaysLastMonth: total(comparable), months: months,
                                movers: Array(movers.prefix(moverCount)), projection: projection,
                                isApproximate: approximate)
    }
}
```

- [ ] **Step 4: Run the tests**

Run: `xcodebuild test … -only-testing:GerFinTests/SpendingInsightsTests -quiet`
Expected: PASS (7 tests).

- [ ] **Step 5: Commit**

```bash
git add GerFin/Features/Dashboard/SpendingInsights.swift GerFinTests/SpendingInsightsTests.swift
git commit -m "feat(dashboard): compute spending insights locally"
```

---
### Task 12: Dashboard on local data

**Files:**
- Modify: `GerFin/Resources/Localizable.xcstrings` (all new `sync.*` / `dashboard.*` keys for Tasks 4–13)
- Create: `GerFin/Features/Dashboard/DashboardState.swift` (`DashboardState`, `DashboardContent`, `TransactionItem`)
- Modify (rewrite): `GerFin/Features/Dashboard/DashboardViewModel.swift`, `DashboardView.swift`, `BalanceCard.swift`, `MonthSummaryCard.swift`, `RecentTransactionsCard.swift`, `TransactionRow.swift`
- Modify: `GerFin/Core/Utils/Formatters.swift` (approximate prefix), `GerFin/App/AppEnvironment.swift`, `GerFin/App/RootView.swift`
- Delete: `GerFin/Features/Dashboard/LoadState.swift`, `GerFin/Shared/Models/ReportModels.swift`, `GerFin/Shared/Models/BudgetModels.swift`; in `GerFin/Shared/Models/TransactionModels.swift` delete `struct Transaction` (keep `TransactionType`); in `Endpoints.swift` delete `netWorth`, `cashFlow`, `budgets`, `budget(id:)`, `monthTransactions`; in `StubAPIClient.demoReplies` delete the `reports/*`, `budgets*` and `transactions` entries
- Test: `GerFinTests/DashboardViewModelTests.swift` (rewrite), `GerFinTests/MonthSummaryTests.swift`, `GerFinTests/ModelDecodingTests.swift`, `GerFinTests/EndpointsTests.swift`, `GerFinTests/StubAPIClientTests.swift`, `GerFinTests/AppEnvironmentTests.swift`

**Interfaces:**
- Consumes: `LocalReader` (Task 4), `SyncEngine`/`SyncStatus`/`NetworkMonitoring` (Task 8), `SessionCoordinator` (Task 7), `DashboardFigures` (Task 10), `SpendingInsights` (Task 11), `ChangeWriter`, `TransactionRepository`.
- Produces:
  - `struct TransactionItem: Identifiable, Equatable, Sendable` — `id, type, amount, description, categoryName: String?, currency, date, status: RowSyncStatus?`, `isIncome`, `static let placeholder`.
  - `struct DashboardContent: Equatable` — `baseCurrency, netWorth: Figure, cashFlow: CashFlowFigure, budgetLeft: BudgetLeftFigure?, recent: [TransactionItem], insights: SpendingInsights, pendingCount: Int`.
  - `enum DashboardState: Equatable { case settingUp, unavailableOffline, ready(DashboardContent) }`.
  - `@MainActor @Observable final class DashboardViewModel` — `init(reader:engine:coordinator:now:calendar:)`; `state`, `errorMessage`, `status: SyncStatus`, `revision: Int`; `reload()`; `refresh() async`; `dismissError()`; `hasUnsyncedChanges: Bool`; `logOut() async`; `static let recentLimit = 5`, `static let fallbackCurrency = "USD"`.
  - `AppEnvironment` gains `reader`, `writer`, `transactions: TransactionRepository`, `engine: SyncEngine`, `network: any NetworkMonitoring`, and wires `writer.onWrite` → `engine.requestSync(after: .seconds(1))` + `engine.refreshCounts()`, `coordinator.onSignedIn` → `engine.requestSync()`, `network.onChange(true)` → `engine.requestSync()`.
  - `Formatters.currency(_:code:approximate:)`.

- [ ] **Step 1: Add every new string key**

Run from the repository root (it rewrites the catalog in its existing one-line-per-key style and fails if a key already exists):

```bash
python3 - <<'EOF'
import json
path = "GerFin/Resources/Localizable.xcstrings"
catalog = json.load(open(path, encoding="utf-8"))
def unit(value): return {"stringUnit": {"state": "translated", "value": value}}
def plain(value): return {"extractionState": "manual", "localizations": {"en": unit(value)}}
def plural(one, other): return {"extractionState": "manual", "localizations": {"en": {"variations": {"plural": {"one": unit(one), "other": unit(other)}}}}}
new = {
    "sync.blocked": plain("Waiting for an earlier change that couldn't sync"),
    "sync.item.unknown": plain("Item"),
    "sync.item.budget": plain("Budget"),
    "sync.item.settings": plain("Settings"),
    "sync.offline": plain("Offline"),
    "sync.offlineUpdated %@": plain("Offline · updated %@"),
    "sync.syncing": plain("Syncing…"),
    "sync.signIn": plain("Sign in to sync"),
    "sync.error %@": plain("Couldn't sync: %@"),
    "sync.failed %lld": plural("%lld change couldn't sync", "%lld changes couldn't sync"),
    "sync.pending": plain("Pending"),
    "sync.notSynced": plain("Not synced"),
    "sync.pendingCaption %lld": plural("Includes %lld pending change", "Includes %lld pending changes"),
    "sync.failedTitle": plain("Changes not synced"),
    "sync.retry": plain("Retry"),
    "sync.discard": plain("Discard"),
    "sync.done": plain("Done"),
    "sync.logoutTitle": plain("Log out with unsynced changes?"),
    "sync.logoutMessage": plain("Changes that haven't synced yet will be lost."),
    "sync.logoutConfirm": plain("Log Out Anyway"),
    "dashboard.settingUp": plain("Setting up…"),
    "dashboard.unavailableOffline": plain("Not available offline yet. Connect to the internet to load your data."),
    "dashboard.spending.title": plain("Spending"),
    "dashboard.spending.thisMonth": plain("This month so far"),
    "dashboard.spending.less %@": plain("%@ less than last month"),
    "dashboard.spending.more %@": plain("%@ more than last month"),
    "dashboard.spending.noComparison": plain("No spending at this point last month"),
    "dashboard.spending.average": plain("Average"),
    "dashboard.spending.movers": plain("Biggest changes"),
    "dashboard.spending.projection %@": plain("On track for %@ this month"),
    "dashboard.spending.lastMonth %@": plain("Last month: %@"),
    "dashboard.spending.overBudget %@": plain("%@ over budget"),
    "dashboard.spending.underBudget %@": plain("%@ under budget"),
    "dashboard.spending.tooEarly": plain("Too early to project"),
    "dashboard.spending.uncategorized": plain("Uncategorized"),
    "dashboard.spending.chartMonth": plain("Month"),
    "dashboard.spending.chartAmount": plain("Amount"),
}
for key in new:
    assert key not in catalog["strings"], key
catalog["strings"].update(new)
def fmt(value):
    if isinstance(value, dict):
        return "{ " + ", ".join(f"{json.dumps(k, ensure_ascii=False)} : {fmt(v)}" for k, v in value.items()) + " }"
    return json.dumps(value, ensure_ascii=False)
lines = [f"    {json.dumps(k, ensure_ascii=False)} : {fmt(v)}" for k, v in catalog["strings"].items()]
with open(path, "w", encoding="utf-8") as out:
    out.write('{\n  "sourceLanguage" : "en",\n  "version" : "1.0",\n  "strings" : {\n' + ",\n".join(lines) + "\n  }\n}\n")
EOF
python3 -c "import json; json.load(open('GerFin/Resources/Localizable.xcstrings'))" && git diff --stat GerFin/Resources/Localizable.xcstrings
```

Expected: the JSON loads and the diff shows 37 added lines (existing lines unchanged).

- [ ] **Step 2: Write the failing view-model tests**

Replace `GerFinTests/DashboardViewModelTests.swift`:

```swift
import Foundation
import Testing
@testable import GerFin

@MainActor
struct DashboardViewModelTests {
    let api = StubAPIClient()
    let store: LocalStore
    let writer: ChangeWriter
    let network = FixedNetworkMonitor(isOnline: true)
    let engine: SyncEngine
    let session = SessionStore(tokenStore: InMemoryTokenStore(token: "tok"))
    let model: DashboardViewModel
    let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }()

    init() throws {
        store = try Fixtures.store()
        writer = ChangeWriter(store: store)
        engine = SyncEngine(store: store, api: api, network: network, sleep: { _ in throw CancellationError() })
        api.setReply(.json(SyncEnginePushTests.emptyFeed), for: "sync/changes")
        api.setReply(.json("[]"), for: "currencies/rates")
        model = DashboardViewModel(reader: LocalReader(store: store), engine: engine,
                                   coordinator: SessionCoordinator(api: api, session: session, store: store),
                                   now: { Fixtures.date("2026-10-09T12:00:00Z") }, calendar: calendar)
    }

    private func seedSyncedData() throws {
        try Fixtures.seed(store, [
            Fixtures.settings(baseCurrency: "VND"),
            Fixtures.account("acc-1", balance: 10_000_000),
            Fixtures.category("cat-1", name: "Food"),
            Fixtures.budget(amount: 3_000_000),
            Fixtures.transaction("t-old", amount: -1_000_000, date: "2026-10-02T09:00:00Z"),
            Fixtures.transaction("t-salary", amount: 5_000_000, date: "2026-10-03T09:00:00Z"),
        ])
        try store.state().lastSyncedAt = Fixtures.date("2026-10-09T08:00:00Z")
        try store.save()
    }

    private var content: DashboardContent? {
        if case .ready(let content) = model.state { content } else { nil }
    }

    @Test func settingUpBeforeTheFirstSync() {
        model.reload()
        #expect(model.state == .settingUp)
    }

    @Test func unavailableWhenOfflineAndNeverSynced() async {
        network.isOnline = false
        await model.refresh()
        #expect(model.state == .unavailableOffline)
    }

    @Test func readyContentComesFromLocalData() throws {
        try seedSyncedData()

        model.reload()

        let content = try #require(content)
        #expect(content.baseCurrency == "VND")
        #expect(content.netWorth == Figure(amount: 10_000_000, isApproximate: false))
        #expect(content.cashFlow == CashFlowFigure(income: 5_000_000, expense: -1_000_000, isApproximate: false))
        #expect(content.budgetLeft == BudgetLeftFigure(remaining: 2_000_000, total: 3_000_000, currency: "VND", isApproximate: false))
        #expect(content.recent.map(\.id) == ["t-salary", "t-old"])
        #expect(content.recent.first?.categoryName == "Food")
        #expect(content.recent.first?.currency == "VND")
        #expect(content.insights.monthToDate == 1_000_000)
        #expect(content.pendingCount == 0)
    }

    @Test func localWriteShowsUpImmediatelyWithPendingMarker() throws {
        try seedSyncedData()
        let repository = TransactionRepository(store: store, writer: writer, makeId: { "t-new" })
        try repository.create(type: .expense, amount: -200_000, description: "Dinner", categoryId: "cat-1",
                              accountId: "acc-1", date: Fixtures.date("2026-10-09T10:00:00Z"))

        model.reload()

        let content = try #require(content)
        #expect(content.netWorth.amount == 9_800_000)
        #expect(content.recent.first?.id == "t-new")
        #expect(content.recent.first?.status == .pending)
        #expect(content.pendingCount == 1)
        #expect(content.budgetLeft?.remaining == 1_800_000)
    }

    @Test func refreshSyncsThenShowsData() async throws {
        try Fixtures.seed(store, [Fixtures.settings(), Fixtures.account("acc-1", balance: 42)])

        await model.refresh()

        #expect(content?.netWorth.amount == 42)
        #expect(model.status.lastSyncedAt != nil)
    }

    @Test func logOutWipesLocalData() async throws {
        try seedSyncedData()
        await model.logOut()
        #expect(try store.records(.account).isEmpty)
        #expect(session.isAuthenticated == false)
    }

    @Test func unsyncedChangesAreReported() async throws {
        try seedSyncedData()
        try writer.create(Fixtures.transaction("t9"), body: .object([:]))
        engine.refreshCounts()
        #expect(model.hasUnsyncedChanges)
    }
}
```

Replace `GerFinTests/MonthSummaryTests.swift`:

```swift
import Testing
@testable import GerFin

struct MonthSummaryTests {
    @Test func expensesShowPositiveMagnitude() {
        let summary = MonthSummary(cashFlow: CashFlowFigure(income: 8_500_000, expense: -6_200_000), currency: "VND")
        #expect(summary.income == "₫8,500,000")
        #expect(summary.expenses == "₫6,200,000")
        #expect(summary.savings == "₫2,300,000")
    }

    @Test func savingsKeepsNegativeSignAndApproximateMarker() {
        let summary = MonthSummary(cashFlow: CashFlowFigure(income: 100, expense: -300, isApproximate: true), currency: "VND")
        #expect(summary.expenses == "≈ ₫300")
        #expect(summary.savings == "≈ −₫200")
    }
}
```

In `GerFinTests/ModelDecodingTests.swift` delete the tests `decodesNetWorthIgnoringAccounts`, `decodesCashFlowActual`, `identifiesOverallMonthlyBudget`, `decodesBudgetDetail`, `decodesTransactionWithNestedCategoryAndAccount`, `transactionCurrencyFallsBackToBase`.
In `GerFinTests/EndpointsTests.swift` delete `dashboardEndpointsAreAuthenticatedGets`.
In `GerFinTests/StubAPIClientTests.swift`: in `demoRepliesDecodeForEveryEndpoint` delete the lines for `netWorth`, `cashFlow`, `budgets`, `budget(id:)` and `monthTransactions`; rewrite `recordsRequestsInOrder`, `failureReplyThrows`, `missingStubIs404` to use `Endpoints.me()` and `Endpoints.exchangeRates()` (paths `users/me`, `currencies/rates`).

- [ ] **Step 3: Run to see them fail**

Run: `xcodebuild test … -only-testing:GerFinTests/DashboardViewModelTests -only-testing:GerFinTests/MonthSummaryTests -quiet`
Expected: build failure — `extra arguments 'reader', 'engine'` / `cannot find 'DashboardContent' in scope`.

- [ ] **Step 4: Implement state types and the view model**

`GerFin/Features/Dashboard/DashboardState.swift`:

```swift
import Foundation

/// A row of the recent-transactions card.
struct TransactionItem: Identifiable, Equatable, Sendable {
    let id: String
    let type: TransactionType
    /// Signed, in `currency` (the account's).
    let amount: Double
    let description: String
    let categoryName: String?
    let currency: String
    let date: Date
    let status: RowSyncStatus?

    var isIncome: Bool { type == .income }

    static let placeholder = TransactionItem(id: "placeholder", type: .expense, amount: -100_000,
                                             description: "Placeholder transaction", categoryName: "Category",
                                             currency: "VND", date: .now, status: nil)
}

struct DashboardContent: Equatable {
    let baseCurrency: String
    let netWorth: Figure
    let cashFlow: CashFlowFigure
    let budgetLeft: BudgetLeftFigure?
    let recent: [TransactionItem]
    let insights: SpendingInsights
    /// Rows with queued changes (shown as "includes N pending").
    let pendingCount: Int
}

enum DashboardState: Equatable {
    /// Signed in, waiting for the first sync.
    case settingUp
    /// Nothing synced yet and no connection.
    case unavailableOffline
    case ready(DashboardContent)
}
```

Replace `GerFin/Features/Dashboard/DashboardViewModel.swift`:

```swift
import Foundation
import Observation

/// Builds the dashboard from local data only; syncing happens in the background (design §7).
@MainActor
@Observable
final class DashboardViewModel {
    static let recentLimit = 5
    /// The API's default base currency.
    static let fallbackCurrency = "USD"

    private(set) var state: DashboardState = .settingUp
    private(set) var errorMessage: String?
    let status: SyncStatus

    @ObservationIgnored private let reader: LocalReader
    @ObservationIgnored private let engine: SyncEngine
    @ObservationIgnored private let coordinator: SessionCoordinator
    @ObservationIgnored private let now: () -> Date
    @ObservationIgnored private let calendar: Calendar

    init(reader: LocalReader, engine: SyncEngine, coordinator: SessionCoordinator,
         now: @escaping () -> Date = Date.init, calendar: Calendar = .current) {
        self.reader = reader
        self.engine = engine
        self.coordinator = coordinator
        self.now = now
        self.calendar = calendar
        status = engine.status
    }

    /// Changes after every local save or pull; the view reloads on change.
    var revision: Int { reader.revision }

    var hasUnsyncedChanges: Bool { status.pendingCount + status.failedCount > 0 }

    func reload() {
        do {
            state = try makeState()
            errorMessage = nil
        } catch {
            errorMessage = String(localized: "errors.unexpected")
        }
    }

    func refresh() async {
        await engine.syncNow()
        reload()
    }

    func dismissError() {
        errorMessage = nil
    }

    func logOut() async {
        do {
            try await coordinator.logOut()
        } catch {
            errorMessage = String(localized: "errors.unexpected")
        }
    }

    private func makeState() throws -> DashboardState {
        guard try reader.lastSyncedAt() != nil else {
            return status.phase == .offline ? .unavailableOffline : .settingUp
        }
        let now = now()
        let baseCurrency = try reader.settings()?.baseCurrency ?? Self.fallbackCurrency
        let figures = DashboardFigures(accounts: try reader.all(AccountDTO.self), baseCurrency: baseCurrency,
                                       rates: try reader.rates())
        let monthStart = calendar.dateInterval(of: .month, for: now)?.start ?? now
        let windowStart = calendar.date(byAdding: .month, value: -(SpendingInsights.monthsShown - 1), to: monthStart) ?? monthStart
        let budget = DashboardFigures.overallBudget(in: try reader.all(BudgetDTO.self), now: now)
        let transactions = try reader.transactions(from: min(windowStart, budget?.periodStart ?? windowStart), to: .distantFuture)
        let categoryNames = Dictionary(try reader.all(CategoryDTO.self).map { ($0.id, $0.name) },
                                       uniquingKeysWith: { first, _ in first })
        let statuses = try reader.rowStatuses()
        let budgetLeft = budget.map { figures.budgetLeft($0, transactions: transactions) }
        let budgetInBase = budgetLeft.flatMap { figures.converter.convert($0.total, from: $0.currency, to: baseCurrency) }

        let recent = try reader.latestTransactions(limit: Self.recentLimit).map { tx in
            TransactionItem(id: tx.id, type: tx.type, amount: tx.amount, description: tx.description,
                            categoryName: categoryNames[tx.categoryId],
                            currency: figures.accountsById[tx.accountId]?.currency ?? baseCurrency,
                            date: tx.transactionDate, status: statuses[tx.id])
        }

        return .ready(DashboardContent(
            baseCurrency: baseCurrency,
            netWorth: figures.netWorth(pending: try reader.pendingEffects()),
            cashFlow: figures.cashFlow(transactions, from: monthStart, through: now),
            budgetLeft: budgetLeft,
            recent: recent,
            insights: SpendingInsights.make(transactions: transactions, categoryNames: categoryNames,
                                            accounts: figures.accountsById, baseCurrency: baseCurrency,
                                            converter: figures.converter, overallBudget: budgetInBase,
                                            now: now, calendar: calendar),
            pendingCount: statuses.values.filter { $0 == .pending }.count
        ))
    }
}
```

- [ ] **Step 5: Rework the cards**

`GerFin/Core/Utils/Formatters.swift` — add inside `enum Formatters`:

```swift
    /// `≈ ` marks a total that left out amounts it could not convert.
    static func currency(_ amount: Double, code: String, approximate: Bool) -> String {
        (approximate ? "≈ " : "") + currency(amount, code: code)
    }
```

Replace `GerFin/Features/Dashboard/BalanceCard.swift`:

```swift
import SwiftUI

struct BalanceCard: View {
    /// `nil` while setting up (placeholder).
    let netWorth: Figure?
    let monthNet: Double?
    let currency: String
    let pendingCount: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("dashboard.totalBalance")
                .font(.headline.weight(.medium))

            Text(Formatters.currency(netWorth?.amount ?? 0, code: currency, approximate: netWorth?.isApproximate ?? false))
                .font(.largeTitle.bold())
                .redacted(reason: netWorth == nil ? .placeholder : [])

            if let monthNet {
                Label {
                    Text("dashboard.thisMonthChange \(Formatters.signedCurrency(monthNet, code: currency, positive: monthNet >= 0))")
                } icon: {
                    Image(systemName: monthNet >= 0 ? "arrow.up.right" : "arrow.down.right")
                }
                .font(.subheadline)
            }

            if pendingCount > 0 {
                Text("sync.pendingCaption \(pendingCount)")
                    .font(.caption)
                    .opacity(0.85)
            }
        }
        .foregroundStyle(.white)
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            LinearGradient(colors: [AppColors.primary, AppColors.primary.opacity(0.8)],
                           startPoint: .topLeading, endPoint: .bottomTrailing),
            in: RoundedRectangle(cornerRadius: 12)
        )
        .shadow(color: .black.opacity(0.15), radius: 6, y: 3)
    }
}
```

Replace `GerFin/Features/Dashboard/MonthSummaryCard.swift`:

```swift
import SwiftUI

struct MonthSummaryCard: View {
    /// `nil` while setting up (placeholder).
    let cashFlow: CashFlowFigure?
    let budgetLeft: BudgetLeftFigure?
    let currency: String

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("dashboard.thisMonth")
                .font(.headline)

            Grid(horizontalSpacing: 16, verticalSpacing: 16) {
                GridRow {
                    SummaryItem(title: "dashboard.income", systemImage: "arrow.down", color: AppColors.income,
                                value: summary?.income, isPlaceholder: cashFlow == nil)
                    SummaryItem(title: "dashboard.expenses", systemImage: "arrow.up", color: AppColors.expense,
                                value: summary?.expenses, isPlaceholder: cashFlow == nil)
                }
                GridRow {
                    SummaryItem(title: "dashboard.savings", systemImage: "banknote", color: AppColors.savings,
                                value: summary?.savings, isPlaceholder: cashFlow == nil)
                    SummaryItem(title: "dashboard.budgetLeft", systemImage: "wallet.bifold", color: AppColors.budget,
                                value: budgetText, isPlaceholder: cashFlow == nil)
                }
            }
        }
        .cardStyle()
    }

    private var summary: MonthSummary? {
        cashFlow.map { MonthSummary(cashFlow: $0, currency: currency) }
    }

    private var budgetText: String? {
        guard cashFlow != nil else { return nil }
        guard let budgetLeft else { return "—" }
        return Formatters.currency(budgetLeft.remaining, code: budgetLeft.currency, approximate: budgetLeft.isApproximate)
    }
}

/// Display strings for the month tiles. Expense is negative; the Expenses tile shows its magnitude.
struct MonthSummary: Equatable {
    let income: String
    let expenses: String
    let savings: String

    init(cashFlow: CashFlowFigure, currency: String) {
        let approximate = cashFlow.isApproximate
        income = Formatters.currency(cashFlow.income, code: currency, approximate: approximate)
        expenses = Formatters.currency(abs(cashFlow.expense), code: currency, approximate: approximate)
        savings = Formatters.currency(cashFlow.net, code: currency, approximate: approximate)
    }
}

private struct SummaryItem: View {
    let title: LocalizedStringKey
    let systemImage: String
    let color: Color
    let value: String?
    let isPlaceholder: Bool

    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: systemImage)
                .font(.title3)
                .foregroundStyle(color)
                .padding(12)
                .background(color.opacity(0.1), in: RoundedRectangle(cornerRadius: 12))
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(value ?? "₫0,000,000")
                .font(.subheadline.bold())
                .redacted(reason: isPlaceholder ? .placeholder : [])
        }
        .frame(maxWidth: .infinity)
    }
}
```

(`MonthSummaryTests` expects the income tile with `approximate: false` as `"₫8,500,000"` and the approximate savings as `"≈ −₫200"` — both follow from the code above.)

Replace `GerFin/Features/Dashboard/RecentTransactionsCard.swift`:

```swift
import SwiftUI

struct RecentTransactionsCard: View {
    /// `nil` while setting up (placeholder rows).
    let items: [TransactionItem]?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("dashboard.recentTransactions")
                    .font(.headline)
                Spacer()
                Button("dashboard.viewAll") {}
                    .font(.subheadline)
                    .foregroundStyle(AppColors.primary)
            }

            if let items {
                if items.isEmpty {
                    Text("dashboard.noTransactions")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .padding(.vertical, 8)
                } else {
                    ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                        if index > 0 { Divider() }
                        TransactionRow(item: item)
                    }
                }
            } else {
                ForEach(0..<3, id: \.self) { _ in
                    TransactionRow(item: .placeholder)
                }
                .redacted(reason: .placeholder)
            }
        }
        .cardStyle()
    }
}
```

Replace `GerFin/Features/Dashboard/TransactionRow.swift`:

```swift
import SwiftUI

struct TransactionRow: View {
    let item: TransactionItem

    private var color: Color { item.isIncome ? AppColors.income : AppColors.expense }

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: CategoryIcon.symbol(for: item.categoryName))
                .foregroundStyle(color)
                .frame(width: 36, height: 36)
                .background(color.opacity(0.1), in: RoundedRectangle(cornerRadius: 8))

            VStack(alignment: .leading, spacing: 2) {
                Text(item.description)
                    .font(.subheadline.weight(.medium))
                    .lineLimit(1)
                HStack(spacing: 6) {
                    Text(item.categoryName ?? "")
                    switch item.status {
                    case .pending?:
                        Label("sync.pending", systemImage: "clock")
                            .accessibilityIdentifier("transaction.pending")
                    case .failed?:
                        Label("sync.notSynced", systemImage: "exclamationmark.triangle")
                            .foregroundStyle(AppColors.expense)
                    case nil:
                        EmptyView()
                    }
                }
                .font(.caption)
                .foregroundStyle(.secondary)
                .labelStyle(.titleAndIcon)
            }

            Spacer(minLength: 8)

            VStack(alignment: .trailing, spacing: 2) {
                Text(Formatters.signedCurrency(item.amount, code: item.currency, positive: item.isIncome))
                    .font(.subheadline.bold())
                    .foregroundStyle(color)
                Text(Formatters.date(item.date))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 8)
    }
}
```

Replace `GerFin/Features/Dashboard/DashboardView.swift`:

```swift
import SwiftUI

struct DashboardView: View {
    @State private var model: DashboardViewModel

    init(model: DashboardViewModel) {
        _model = State(initialValue: model)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("dashboard.welcome")
                            .font(.title2.bold())
                        Text("dashboard.overview")
                            .foregroundStyle(.secondary)
                    }
                    .padding(.bottom, 8)

                    if let message = model.errorMessage {
                        ErrorBanner(message: message, onDismiss: { model.dismissError() })
                    }

                    content
                }
                .padding(16)
                .padding(.bottom, 72)
            }
            .background(AppColors.background)
            .refreshable { await model.refresh() }
            .task {
                model.reload()
                await model.refresh()
            }
            .onChange(of: model.revision) { model.reload() }
            .onChange(of: model.status.phase) { model.reload() }
            .navigationTitle("dashboard.title")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button {} label: { Image(systemName: "bell") }
                        .accessibilityLabel(Text("dashboard.notifications"))
                    Menu {
                        Button("auth.logout", role: .destructive) { Task { await model.logOut() } }
                    } label: {
                        Image(systemName: "person.crop.circle")
                    }
                    .accessibilityLabel(Text("dashboard.account"))
                    .accessibilityIdentifier("dashboard.accountMenu")
                }
            }
            .overlay(alignment: .bottomTrailing) {
                Button {} label: {
                    Image(systemName: "plus")
                        .font(.title2.weight(.semibold))
                        .foregroundStyle(.white)
                        .frame(width: 56, height: 56)
                        .background(AppColors.primary, in: Circle())
                        .shadow(color: .black.opacity(0.2), radius: 4, y: 2)
                }
                .accessibilityLabel(Text("dashboard.add"))
                .padding(24)
            }
        }
    }

    @ViewBuilder
    private var content: some View {
        switch model.state {
        case .settingUp:
            Text("dashboard.settingUp")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            BalanceCard(netWorth: nil, monthNet: nil, currency: DashboardViewModel.fallbackCurrency, pendingCount: 0)
            MonthSummaryCard(cashFlow: nil, budgetLeft: nil, currency: DashboardViewModel.fallbackCurrency)
            RecentTransactionsCard(items: nil)
        case .unavailableOffline:
            Label("dashboard.unavailableOffline", systemImage: "wifi.slash")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .cardStyle()
        case .ready(let content):
            BalanceCard(netWorth: content.netWorth, monthNet: content.cashFlow.net,
                        currency: content.baseCurrency, pendingCount: content.pendingCount)
            MonthSummaryCard(cashFlow: content.cashFlow, budgetLeft: content.budgetLeft, currency: content.baseCurrency)
            QuickActionsCard()
            RecentTransactionsCard(items: content.recent)
        }
    }
}

#Preview {
    let environment = AppEnvironment.make(arguments: [AppEnvironment.stubLaunchArgument], info: [:])
    DashboardView(model: DashboardViewModel(reader: environment.reader, engine: environment.engine,
                                            coordinator: environment.coordinator))
}
```

- [ ] **Step 6: Wire the environment and root view**

Replace `GerFin/App/AppEnvironment.swift` with the Task 7 version plus the sync pieces:

```swift
import Foundation

/// Composition root: decides which token store, API client, database and network monitor the app runs with.
@MainActor
struct AppEnvironment {
    static let stubLaunchArgument = "-uiTestStubAPI"

    let session: SessionStore
    let api: any APIClient
    let store: LocalStore
    let reader: LocalReader
    let writer: ChangeWriter
    let transactions: TransactionRepository
    let engine: SyncEngine
    let network: any NetworkMonitoring
    let coordinator: SessionCoordinator

    static func make(
        arguments: [String] = ProcessInfo.processInfo.arguments,
        info: [String: Any] = Bundle.main.infoDictionary ?? [:]
    ) -> AppEnvironment {
        if arguments.contains(stubLaunchArgument) {
            return assemble(session: SessionStore(tokenStore: InMemoryTokenStore()), api: StubAPIClient(),
                            store: openStore(inMemory: true), network: FixedNetworkMonitor(isOnline: true))
        }
        let tokenStore = KeychainTokenStore()
        let session = SessionStore(tokenStore: tokenStore)
        let baseURL = apiBaseURL(from: info)
        let refreshClient = LiveAPIClient(baseURL: baseURL, tokens: NoAccessToken())
        let auth = AuthSession(
            store: tokenStore,
            onNeedsSignIn: { await MainActor.run { session.needsSignIn = true } },
            refresher: { try await refreshClient.send(Endpoints.refresh(token: $0)) }
        )
        return assemble(session: session, api: LiveAPIClient(baseURL: baseURL, tokens: auth),
                        store: openStore(inMemory: false), network: NetworkMonitor())
    }

    static func apiBaseURL(from info: [String: Any]) -> URL {
        guard let raw = info["APIBaseURL"] as? String, let url = URL(string: raw), url.scheme != nil else {
            fatalError("APIBaseURL missing or invalid in Info.plist — check Config/*.xcconfig")
        }
        return url
    }

    static func assemble(session: SessionStore, api: any APIClient, store: LocalStore,
                         network: any NetworkMonitoring) -> AppEnvironment {
        let writer = ChangeWriter(store: store)
        let engine = SyncEngine(store: store, api: api, network: network)
        let coordinator = SessionCoordinator(api: api, session: session, store: store)
        writer.onWrite = {
            engine.refreshCounts()
            engine.requestSync(after: .seconds(1))
        }
        coordinator.onSignedIn = { engine.requestSync() }
        network.onChange = { online in if online { engine.requestSync() } }
        return AppEnvironment(session: session, api: api, store: store, reader: LocalReader(store: store),
                              writer: writer, transactions: TransactionRepository(store: store, writer: writer),
                              engine: engine, network: network, coordinator: coordinator)
    }

    private static func openStore(inMemory: Bool) -> LocalStore {
        do {
            return try LocalStore(inMemory: inMemory)
        } catch {
            fatalError("Cannot open the local database: \(error)")
        }
    }
}
```

`GerFin/App/RootView.swift` — the dashboard branch becomes:

```swift
                DashboardView(model: DashboardViewModel(reader: environment.reader, engine: environment.engine,
                                                        coordinator: environment.coordinator))
```

- [ ] **Step 7: Delete the old dashboard API code**

- Delete files `GerFin/Features/Dashboard/LoadState.swift`, `GerFin/Shared/Models/ReportModels.swift`, `GerFin/Shared/Models/BudgetModels.swift`.
- In `GerFin/Shared/Models/TransactionModels.swift` delete `struct Transaction` (keep `enum TransactionType`).
- In `GerFin/Core/Network/Endpoints.swift` delete `netWorth()`, `cashFlow()`, `budgets()`, `budget(id:)`, `monthTransactions()`.
- In `StubAPIClient.demoReplies` delete the `reports/net-worth`, `reports/cash-flow`, `budgets`, `budgets/b1`, `transactions` entries (Task 14 adds the demo feed).
- `rtk proxy grep -rn "LoadState\|NetWorth\|CashFlowSummary\|BudgetDetail\|monthTransactions\|Transaction(" GerFin GerFinTests` must print nothing except `TransactionDTO(`/`TransactionItem(` matches.

- [ ] **Step 8: Run the tests**

Run: `xcodebuild test … -only-testing:GerFinTests -quiet`
Expected: PASS — every suite (`AppEnvironmentTests` unchanged expectations still hold).

- [ ] **Step 9: Commit**

```bash
git add -A GerFin GerFinTests
git commit -m "feat(dashboard): read the dashboard from the local store"
```

---
### Task 13: Spending card, sync banner, failed changes, log-out warning

**Files:**
- Create: `GerFin/Features/Dashboard/SpendingCard.swift`
- Create: `GerFin/Features/Dashboard/SyncBanner.swift` (`SyncBannerKind` + view)
- Create: `GerFin/Features/Dashboard/FailedChangesModel.swift`, `GerFin/Features/Dashboard/FailedChangesView.swift`
- Modify: `GerFin/Features/Dashboard/DashboardView.swift`, `GerFin/App/RootView.swift`
- Test: `GerFinTests/SyncBannerKindTests.swift`, `GerFinTests/FailedChangesModelTests.swift`

**Interfaces:**
- Consumes: `SyncStatus` (Task 8), `SpendingInsights` (Task 11), `LocalReader.failedChanges()`, `ChangeWriter.retry/discard` (Tasks 3–4), `DashboardViewModel` (Task 12).
- Produces:
  - `enum SyncBannerKind: Equatable { case none, syncing, offline(lastSyncedAt: Date?), signIn, failed(Int), error(String) }` with `static func resolve(phase:failedCount:lastSyncedAt:) -> SyncBannerKind` — priority: sign-in, offline, failed, error, syncing.
  - `struct SyncBanner: View` — `init(status: SyncStatus, signIn: @escaping () -> Void, showFailed: @escaping () -> Void)`; accessibility identifier `sync.banner`.
  - `@MainActor @Observable final class FailedChangesModel` — `init(reader:writer:)`; `changes: [FailedChange]`; `errorMessage: String?`; `reload()`; `retry(_:)`; `discard(_:)`.
  - `struct FailedChangesView: View` — `init(model: FailedChangesModel)`.
  - `struct SpendingCard: View` — `init(insights: SpendingInsights, currency: String)`; accessibility identifier `dashboard.spending`.
  - `DashboardView(model:failedChanges:signIn:)`.

- [ ] **Step 1: Write the failing tests**

`GerFinTests/SyncBannerKindTests.swift`:

```swift
import Foundation
import Testing
@testable import GerFin

struct SyncBannerKindTests {
    let synced = Date(timeIntervalSince1970: 1_800_000_000)

    @Test func signInOutranksEverything() {
        #expect(SyncBannerKind.resolve(phase: .needsSignIn, failedCount: 3, lastSyncedAt: synced) == .signIn)
    }

    @Test func offlineShowsLastSync() {
        #expect(SyncBannerKind.resolve(phase: .offline, failedCount: 2, lastSyncedAt: synced) == .offline(lastSyncedAt: synced))
    }

    @Test func failedChangesBeforeErrorsAndSyncing() {
        #expect(SyncBannerKind.resolve(phase: .syncing, failedCount: 2, lastSyncedAt: nil) == .failed(2))
        #expect(SyncBannerKind.resolve(phase: .error("x"), failedCount: 1, lastSyncedAt: nil) == .failed(1))
    }

    @Test func errorThenSyncingThenNothing() {
        #expect(SyncBannerKind.resolve(phase: .error("boom"), failedCount: 0, lastSyncedAt: nil) == .error("boom"))
        #expect(SyncBannerKind.resolve(phase: .syncing, failedCount: 0, lastSyncedAt: nil) == .syncing)
        #expect(SyncBannerKind.resolve(phase: .idle, failedCount: 0, lastSyncedAt: synced) == .none)
    }
}
```

`GerFinTests/FailedChangesModelTests.swift`:

```swift
import Foundation
import Testing
@testable import GerFin

@MainActor
struct FailedChangesModelTests {
    let store: LocalStore
    let writer: ChangeWriter
    let model: FailedChangesModel

    init() throws {
        store = try Fixtures.store()
        writer = ChangeWriter(store: store)
        model = FailedChangesModel(reader: LocalReader(store: store), writer: writer)
    }

    private func failedCreate(_ id: String, description: String) throws {
        try writer.create(Fixtures.transaction(id, description: description), body: .object([:]))
        let change = try #require(try store.changes(forRow: id).first)
        change.changeStatus = .failed
        change.lastError = "Category not found"
        try store.save()
    }

    @Test func listsFailedChanges() throws {
        try failedCreate("t1", description: "Coffee")
        model.reload()
        #expect(model.changes.map(\.title) == ["Coffee"])
        #expect(model.changes.first?.message == "Category not found")
    }

    @Test func retryRequeuesAndRemovesFromList() throws {
        try failedCreate("t1", description: "Coffee")
        model.reload()

        model.retry(try #require(model.changes.first))

        #expect(model.changes.isEmpty)
        #expect(try store.changes().first?.changeStatus == .queued)
    }

    @Test func discardDropsTheChangeAndTheNeverSyncedRow() throws {
        try failedCreate("t1", description: "Coffee")
        model.reload()

        model.discard(try #require(model.changes.first))

        #expect(model.changes.isEmpty)
        #expect(try store.record(.transaction, id: "t1") == nil)
    }
}
```

- [ ] **Step 2: Run to see them fail**

Run: `xcodebuild test … -only-testing:GerFinTests/SyncBannerKindTests -only-testing:GerFinTests/FailedChangesModelTests -quiet`
Expected: build failure — `cannot find 'SyncBannerKind' in scope`.

- [ ] **Step 3: Implement the banner**

`GerFin/Features/Dashboard/SyncBanner.swift`:

```swift
import SwiftUI

/// The one sync message the dashboard shows (design §7.3).
enum SyncBannerKind: Equatable {
    case none
    case syncing
    case offline(lastSyncedAt: Date?)
    case signIn
    case failed(Int)
    case error(String)

    static func resolve(phase: SyncStatus.Phase, failedCount: Int, lastSyncedAt: Date?) -> SyncBannerKind {
        switch phase {
        case .needsSignIn: return .signIn
        case .offline: return .offline(lastSyncedAt: lastSyncedAt)
        default: break
        }
        if failedCount > 0 { return .failed(failedCount) }
        switch phase {
        case .error(let message): return .error(message)
        case .syncing: return .syncing
        default: return .none
        }
    }
}

struct SyncBanner: View {
    let status: SyncStatus
    let signIn: () -> Void
    let showFailed: () -> Void
    /// "Syncing…" only appears when a run takes longer than a second.
    @State private var syncingIsSlow = false

    var body: some View {
        content
            .font(.footnote)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityIdentifier("sync.banner")
            .task(id: status.phase) {
                syncingIsSlow = false
                guard status.phase == .syncing else { return }
                do {
                    try await Task.sleep(for: .seconds(1))
                    syncingIsSlow = true
                } catch {
                    return
                }
            }
    }

    @ViewBuilder
    private var content: some View {
        switch SyncBannerKind.resolve(phase: status.phase, failedCount: status.failedCount, lastSyncedAt: status.lastSyncedAt) {
        case .none:
            EmptyView()
        case .syncing:
            if syncingIsSlow {
                Label("sync.syncing", systemImage: "arrow.triangle.2.circlepath")
                    .foregroundStyle(.secondary)
            }
        case .offline(let lastSyncedAt):
            Group {
                if let lastSyncedAt {
                    Label("sync.offlineUpdated \(lastSyncedAt.formatted(.relative(presentation: .named)))",
                          systemImage: "wifi.slash")
                } else {
                    Label("sync.offline", systemImage: "wifi.slash")
                }
            }
            .foregroundStyle(.secondary)
        case .signIn:
            Button(action: signIn) {
                Label("sync.signIn", systemImage: "person.crop.circle.badge.exclamationmark")
            }
            .foregroundStyle(AppColors.budget)
        case .failed(let count):
            Button(action: showFailed) {
                Label("sync.failed \(count)", systemImage: "exclamationmark.triangle")
            }
            .foregroundStyle(AppColors.expense)
        case .error(let message):
            Label("sync.error \(message)", systemImage: "exclamationmark.icloud")
                .foregroundStyle(.secondary)
        }
    }
}
```

- [ ] **Step 4: Implement failed changes**

`GerFin/Features/Dashboard/FailedChangesModel.swift`:

```swift
import Foundation
import Observation

@MainActor
@Observable
final class FailedChangesModel {
    private(set) var changes: [FailedChange] = []
    private(set) var errorMessage: String?

    @ObservationIgnored private let reader: LocalReader
    @ObservationIgnored private let writer: ChangeWriter

    init(reader: LocalReader, writer: ChangeWriter) {
        self.reader = reader
        self.writer = writer
    }

    func reload() {
        do {
            changes = try reader.failedChanges()
            errorMessage = nil
        } catch {
            errorMessage = String(localized: "errors.unexpected")
        }
    }

    /// The writer's `onWrite` schedules the next sync.
    func retry(_ change: FailedChange) {
        perform { try writer.retry(seq: change.id) }
    }

    func discard(_ change: FailedChange) {
        perform { try writer.discard(seq: change.id) }
    }

    private func perform(_ action: () throws -> Void) {
        do {
            try action()
            reload()
        } catch {
            errorMessage = String(localized: "errors.unexpected")
        }
    }
}
```

`GerFin/Features/Dashboard/FailedChangesView.swift`:

```swift
import SwiftUI

struct FailedChangesView: View {
    @State private var model: FailedChangesModel
    @Environment(\.dismiss) private var dismiss

    init(model: FailedChangesModel) {
        _model = State(initialValue: model)
    }

    var body: some View {
        NavigationStack {
            List {
                if let message = model.errorMessage {
                    Text(message).foregroundStyle(AppColors.expense)
                }
                ForEach(model.changes) { change in
                    VStack(alignment: .leading, spacing: 8) {
                        Text(change.title).font(.subheadline.weight(.medium))
                        Text(change.message).font(.footnote).foregroundStyle(.secondary)
                        HStack {
                            Button("sync.retry") { model.retry(change) }
                            Spacer()
                            Button("sync.discard", role: .destructive) { model.discard(change) }
                        }
                        .buttonStyle(.borderless)
                        .font(.footnote.bold())
                    }
                    .padding(.vertical, 4)
                }
            }
            .navigationTitle("sync.failedTitle")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("sync.done") { dismiss() }
                }
            }
            .task { model.reload() }
            .onChange(of: model.changes.isEmpty) { _, empty in if empty { dismiss() } }
        }
    }
}
```

- [ ] **Step 5: Implement the spending card**

`GerFin/Features/Dashboard/SpendingCard.swift`:

```swift
import Charts
import SwiftUI

struct SpendingCard: View {
    let insights: SpendingInsights
    let currency: String

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("dashboard.spending.title")
                .font(.headline)

            VStack(alignment: .leading, spacing: 4) {
                Text("dashboard.spending.thisMonth")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text(Formatters.currency(insights.monthToDate, code: currency, approximate: insights.isApproximate))
                    .font(.title2.bold())
                comparison
                    .font(.subheadline)
            }

            Chart {
                ForEach(insights.months, id: \.start) { month in
                    BarMark(x: .value(Text("dashboard.spending.chartMonth"), month.start, unit: .month),
                            y: .value(Text("dashboard.spending.chartAmount"), month.total))
                        .foregroundStyle(month.isCurrent ? AppColors.primary : AppColors.primary.opacity(0.35))
                }
                RuleMark(y: .value(Text("dashboard.spending.average"), insights.averageOfFullMonths))
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 3]))
                    .foregroundStyle(.secondary)
                    .annotation(position: .top, alignment: .leading) {
                        Text("dashboard.spending.average").font(.caption2).foregroundStyle(.secondary)
                    }
            }
            .chartXAxis {
                AxisMarks(values: .stride(by: .month)) { _ in
                    AxisValueLabel(format: .dateTime.month(.abbreviated))
                }
            }
            .chartYAxis(.hidden)
            .frame(height: 140)

            if !insights.movers.isEmpty {
                Text("dashboard.spending.movers")
                    .font(.subheadline.weight(.medium))
                ForEach(insights.movers, id: \.category) { mover in
                    HStack {
                        Text(mover.category)
                        Spacer()
                        Text(Formatters.signedCurrency(mover.change, code: currency, positive: mover.change > 0))
                            .foregroundStyle(mover.change > 0 ? AppColors.expense : AppColors.income)
                    }
                    .font(.footnote)
                }
            }

            projection
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        .cardStyle()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("dashboard.spending")
    }

    @ViewBuilder
    private var comparison: some View {
        if let ratio = insights.changeRatio {
            let percent = abs(ratio).formatted(.percent.precision(.fractionLength(0)))
            if ratio <= 0 {
                Label("dashboard.spending.less \(percent)", systemImage: "arrow.down")
                    .foregroundStyle(AppColors.income)
            } else {
                Label("dashboard.spending.more \(percent)", systemImage: "arrow.up")
                    .foregroundStyle(AppColors.expense)
            }
        } else {
            Text("dashboard.spending.noComparison")
                .foregroundStyle(.secondary)
        }
    }

    @ViewBuilder
    private var projection: some View {
        if let projection = insights.projection {
            VStack(alignment: .leading, spacing: 2) {
                Text("dashboard.spending.projection \(Formatters.currency(projection.total, code: currency))")
                Text("dashboard.spending.lastMonth \(Formatters.currency(projection.lastMonthTotal, code: currency))")
                if let budget = projection.budget {
                    let difference = projection.total - budget
                    if difference > 0 {
                        Text("dashboard.spending.overBudget \(Formatters.currency(difference, code: currency))")
                            .foregroundStyle(AppColors.expense)
                    } else {
                        Text("dashboard.spending.underBudget \(Formatters.currency(-difference, code: currency))")
                    }
                }
            }
        } else {
            Text("dashboard.spending.tooEarly")
        }
    }
}
```

- [ ] **Step 6: Put them on the dashboard**

In `GerFin/Features/Dashboard/DashboardView.swift`:
- add stored properties and change `init`:

```swift
    @State private var model: DashboardViewModel
    @State private var showsFailedChanges = false
    @State private var confirmsLogout = false
    private let failedChanges: FailedChangesModel
    private let signIn: () -> Void

    init(model: DashboardViewModel, failedChanges: FailedChangesModel, signIn: @escaping () -> Void) {
        _model = State(initialValue: model)
        self.failedChanges = failedChanges
        self.signIn = signIn
    }
```

- directly under the header `VStack` (before the error banner) add:

```swift
                    SyncBanner(status: model.status, signIn: signIn, showFailed: { showsFailedChanges = true })
```

- in `content`, `.ready` case, insert after `MonthSummaryCard(...)`:

```swift
            SpendingCard(insights: content.insights, currency: content.baseCurrency)
```

- replace the log-out menu button with

```swift
                        Button("auth.logout", role: .destructive) {
                            if model.hasUnsyncedChanges {
                                confirmsLogout = true
                            } else {
                                Task { await model.logOut() }
                            }
                        }
```

- after `.overlay(alignment: .bottomTrailing) { … }` add:

```swift
            .sheet(isPresented: $showsFailedChanges) {
                FailedChangesView(model: failedChanges)
            }
            .confirmationDialog("sync.logoutTitle", isPresented: $confirmsLogout, titleVisibility: .visible) {
                Button("sync.logoutConfirm", role: .destructive) { Task { await model.logOut() } }
            } message: {
                Text("sync.logoutMessage")
            }
```

- update the `#Preview`:

```swift
#Preview {
    let environment = AppEnvironment.make(arguments: [AppEnvironment.stubLaunchArgument], info: [:])
    DashboardView(model: DashboardViewModel(reader: environment.reader, engine: environment.engine,
                                            coordinator: environment.coordinator),
                  failedChanges: FailedChangesModel(reader: environment.reader, writer: environment.writer),
                  signIn: {})
}
```

In `GerFin/App/RootView.swift`, the dashboard branch becomes:

```swift
                DashboardView(
                    model: DashboardViewModel(reader: environment.reader, engine: environment.engine,
                                              coordinator: environment.coordinator),
                    failedChanges: FailedChangesModel(reader: environment.reader, writer: environment.writer),
                    signIn: { environment.session.needsSignIn = true }
                )
```

- [ ] **Step 7: Run the tests and build**

Run: `xcodebuild test … -only-testing:GerFinTests -quiet`
Expected: PASS. Open the dashboard preview in Xcode or run the app with `-uiTestStubAPI` to eyeball the card (Task 14 adds the demo data).

- [ ] **Step 8: Commit**

```bash
git add GerFin/Features/Dashboard GerFin/App/RootView.swift GerFinTests/SyncBannerKindTests.swift GerFinTests/FailedChangesModelTests.swift
git commit -m "feat(dashboard): add spending card, sync banner and failed changes"
```

---
### Task 14: App wiring, demo data, UI tests

**Files:**
- Create: `GerFin/App/DemoData.swift`
- Modify: `GerFin/Core/Network/StubAPIClient.swift` (demo feed + rates), `GerFin/App/AppEnvironment.swift` (launch arguments), `GerFin/App/RootView.swift` (scene-phase sync, timer, sign-in sheet)
- Test: `GerFinTests/AppEnvironmentTests.swift`, `GerFinTests/StubAPIClientTests.swift`, `GerFinUITests/LoginFlowTests.swift` (check), `GerFinUITests/OfflineLaunchTests.swift` (new)

**Interfaces:**
- Consumes: everything above.
- Produces:
  - `StubAPIClient.demoSyncJSON: String` (one complete feed page) served at `sync/changes`; `currencies/rates` → `[]`.
  - `enum DemoData { static func seed(_ store: LocalStore, now: Date) throws }` — inserts the demo feed as synced rows, sets `lastSyncedAt`, `ownerUserId = "demo-user"`.
  - Launch arguments: `-uiTestStubAPI` (stub API, in-memory store), `-uiTestSignedIn` (demo tokens + seeded store), `-uiTestOffline` (`FixedNetworkMonitor(isOnline: false)`); constants `AppEnvironment.signedInLaunchArgument`, `AppEnvironment.offlineLaunchArgument`.
  - `RootView`: syncs when the scene becomes active, every 5 minutes while active, and presents `AuthView` as a sheet while `session.needsSignIn`.

- [ ] **Step 1: Write the failing tests**

Append to `GerFinTests/AppEnvironmentTests.swift`:

```swift
    @Test func signedInOfflineStubOpensSeededData() throws {
        let environment = AppEnvironment.make(arguments: [AppEnvironment.stubLaunchArgument,
                                                          AppEnvironment.signedInLaunchArgument,
                                                          AppEnvironment.offlineLaunchArgument], info: [:])
        #expect(environment.session.isAuthenticated)
        #expect(environment.network.isOnline == false)
        #expect(try environment.reader.lastSyncedAt() != nil)
        #expect(try environment.reader.all(AccountDTO.self).map(\.balance) == [25_430_000])
    }
```

Append to `GerFinTests/StubAPIClientTests.swift`:

```swift
    @Test func demoFeedDecodesAndSeeds() async throws {
        let api = StubAPIClient()
        let page = try await api.send(Endpoints.syncChanges(cursor: 0))
        #expect(page.hasMore == false)
        #expect(page.changes.transactions.count == 5)
        #expect(try await api.send(Endpoints.exchangeRates()).isEmpty)

        let store = try await MainActor.run { try LocalStore(inMemory: true) }
        try await MainActor.run {
            try DemoData.seed(store, now: .now)
            #expect(try store.records(.transaction).count == 5)
            #expect(try store.state().ownerUserId == "demo-user")
        }
    }
```

Create `GerFinUITests/OfflineLaunchTests.swift`:

```swift
import XCTest

final class OfflineLaunchTests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor
    func testOfflineLaunchShowsCachedDashboardBannerAndSpending() {
        let app = XCUIApplication()
        app.launchArguments = ["-uiTestStubAPI", "-uiTestSignedIn", "-uiTestOffline"]
        app.launch()

        XCTAssertTrue(app.navigationBars["Dashboard"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["₫25,430,000"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Offline'")).firstMatch
            .waitForExistence(timeout: 5))
        XCTAssertTrue(app.descendants(matching: .any)["dashboard.spending"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Grocery Shopping"].exists)
    }
}
```

- [ ] **Step 2: Run to see them fail**

Run: `xcodebuild test … -only-testing:GerFinTests/AppEnvironmentTests -only-testing:GerFinTests/StubAPIClientTests -quiet`
Expected: build failure — `type 'AppEnvironment' has no member 'signedInLaunchArgument'`.

- [ ] **Step 3: Demo feed and seeding**

In `GerFin/Core/Network/StubAPIClient.swift`, inside `extension StubAPIClient`, add the feed and register it in `demoReplies`:

```swift
    /// One complete `GET /sync/changes` page: the demo account, categories, budget and transactions.
    static let demoSyncJSON = #"""
    {
      "changes": {
        "accounts": [{"id":"acc-main","name":"Main","currency":"VND","balance":25430000,"isActive":true}],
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
          {"id":"t2","type":"expense","amount":-450000,"description":"Grocery Shopping","categoryId":"cat-food","accountId":"acc-main","transactionDate":"2026-10-04T09:00:00Z"},
          {"id":"t3","type":"expense","amount":-850000,"description":"Electric Bill","categoryId":"cat-utilities","accountId":"acc-main","transactionDate":"2026-10-03T09:00:00Z"},
          {"id":"t4","type":"expense","amount":-75000,"description":"Coffee Shop","categoryId":"cat-coffee","accountId":"acc-main","transactionDate":"2026-10-03T08:00:00Z"},
          {"id":"t5","type":"income","amount":1200000,"description":"Freelance Project","categoryId":"cat-freelance","accountId":"acc-main","transactionDate":"2026-10-02T09:00:00Z"}
        ],
        "budgets": [{"id":"b1","seriesId":"s1","categoryId":null,"periodType":"monthly","periodStart":"2026-10-01T00:00:00Z","periodEnd":"2026-10-31T00:00:00Z","amount":8000000,"currency":"VND","carriedOver":0,"rollover":false,"isActive":true}],
        "recurringTransactions": [],
        "userSettings": [{"id":"settings-demo","cashFlowMonths":3,"yearOverYearYears":2,"baseCurrency":"VND","defaultAccountId":null}]
      },
      "deleted": [],
      "cursor": 100,
      "hasMore": false
    }
    """#
```

and in `demoReplies` add:

```swift
        "sync/changes": .json(StubAPIClient.demoSyncJSON),
        "currencies/rates": .json("[]"),
```

(`demoReplies` is a `static let` dictionary initialised after `demoSyncJSON`; if the compiler complains about initialisation order, make `demoSyncJSON` a `static var demoSyncJSON: String { … }` computed property.)

`GerFin/App/DemoData.swift`:

```swift
import Foundation

/// Fills a store with the stub feed, for `-uiTestSignedIn` launches and previews.
enum DemoData {
    static let userId = "demo-user"

    @MainActor
    static func seed(_ store: LocalStore, now: Date) throws {
        let page = try JSONCoding.makeDecoder().decode(SyncChanges.self, from: Data(StubAPIClient.demoSyncJSON.utf8))
        for (entity, row) in try page.storedRows() {
            store.context.insert(EntityRecord(table: entity, stored: row, confirmed: true))
        }
        let state = try store.state()
        state.cursor = page.cursor
        state.lastSyncedAt = now
        state.ownerUserId = userId
        try store.save()
    }
}
```

- [ ] **Step 4: Launch arguments**

In `GerFin/App/AppEnvironment.swift`:
- add constants under `stubLaunchArgument`:

```swift
    static let signedInLaunchArgument = "-uiTestSignedIn"
    static let offlineLaunchArgument = "-uiTestOffline"
```

- replace the stub branch of `make` with:

```swift
        if arguments.contains(stubLaunchArgument) {
            let signedIn = arguments.contains(signedInLaunchArgument)
            let tokens = InMemoryTokenStore(tokens: signedIn ? TokenPair(accessToken: "demo-token", refreshToken: "demo-refresh") : nil)
            let store = openStore(inMemory: true)
            if signedIn {
                do {
                    try DemoData.seed(store, now: .now)
                } catch {
                    fatalError("Cannot seed the demo store: \(error)")
                }
            }
            let network = FixedNetworkMonitor(isOnline: !arguments.contains(offlineLaunchArgument))
            return assemble(session: SessionStore(tokenStore: tokens), api: StubAPIClient(), store: store, network: network)
        }
```

- [ ] **Step 5: Root view triggers**

Replace `GerFin/App/RootView.swift`:

```swift
import SwiftUI

/// Auth gate plus app-wide sync triggers (design §6.1).
struct RootView: View {
    static let periodicSync: Duration = .seconds(300)

    let environment: AppEnvironment
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        @Bindable var session = environment.session
        Group {
            if session.isAuthenticated {
                DashboardView(
                    model: DashboardViewModel(reader: environment.reader, engine: environment.engine,
                                              coordinator: environment.coordinator),
                    failedChanges: FailedChangesModel(reader: environment.reader, writer: environment.writer),
                    signIn: { environment.session.needsSignIn = true }
                )
            } else {
                AuthView(model: AuthViewModel(api: environment.api, coordinator: environment.coordinator))
            }
        }
        .animation(.default, value: session.isAuthenticated)
        .tint(AppColors.primary)
        .sheet(isPresented: $session.needsSignIn) {
            AuthView(model: AuthViewModel(api: environment.api, coordinator: environment.coordinator))
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active, session.isAuthenticated { environment.engine.requestSync() }
        }
        .task(id: scenePhase) {
            guard scenePhase == .active else { return }
            while !Task.isCancelled {
                do {
                    try await Task.sleep(for: Self.periodicSync)
                } catch {
                    return
                }
                if environment.session.isAuthenticated { environment.engine.requestSync() }
            }
        }
    }
}
```

(The dashboard's own `.task` performs the launch sync; `onChange` covers returning to the foreground.)

- [ ] **Step 6: Run unit tests, then UI tests**

Run: `xcodebuild test … -only-testing:GerFinTests -quiet` → PASS.
Run: `xcodebuild test -project GerFin.xcodeproj -scheme GerFin -destination 'platform=iOS Simulator,name=iPhone 17' -only-testing:GerFinUITests -quiet`
Expected: PASS — `LoginFlowTests` (login → stub sync → `₫25,430,000`, "Grocery Shopping" → log out) and `OfflineLaunchTests`. If `LoginFlowTests` fails on a simulator diagnostics timeout (seen in the baseline), rerun once before investigating; report both runs.

- [ ] **Step 7: Commit**

```bash
git add GerFin/App GerFin/Core/Network/StubAPIClient.swift GerFinTests GerFinUITests
git commit -m "feat(app): wire sync triggers and offline demo launch"
```

---

### Task 15: Developer docs

**Files:**
- Modify: `CLAUDE.md`

- [ ] **Step 1: Update `CLAUDE.md`**

- In **Structure**, replace the `GerFin/Core` and `GerFin/Shared` lines with:

```
GerFin/Core       Network (APIClient, LiveAPIClient, StubAPIClient, Endpoints), Storage (token stores),
                  Auth (AuthSession, TokenPair), Persistence (LocalStore, EntityRecord, PendingChange, SyncState),
                  Sync (ChangeWriter, SyncEngine, SyncStatus, NetworkMonitor, wire DTOs), Theme, Utils
GerFin/Shared     Models (Codable DTOs), Repositories (LocalReader, TransactionRepository),
                  Session (SessionStore, SessionCoordinator), Views (reusable components)
```

- Add a section after **Conventions**:

```markdown
## Offline-first data
- Screens read through `LocalReader`; they never call the API (auth is the only exception).
- Every edit goes through `ChangeWriter` (or a repository built on it): one save updates the
  `EntityRecord` and queues a `PendingChange`. Never insert or edit records directly elsewhere.
- `SyncEngine` (main actor, same context) pushes queued changes, then pulls `GET /sync/changes`.
  A change is marked sent (`attempts += 1`) before its request; merges only target unsent changes.
- Ids created on the device must be lowercase UUIDs (`TransactionRepository.newId()`).
- Dashboard totals are computed locally (`DashboardFigures`, `SpendingInsights`) with the API's
  formulas: transfer legs excluded, USD-based conversion, only active accounts in net worth.
- A 401 never logs out: `AuthSession` refreshes once; a rejected refresh sets `needsSignIn` and keeps data.
- Design: `docs/superpowers/specs/2026-10-07-offline-first-sync-design.md`.
```

- In **Commands**, add the UI-test launch arguments: `-uiTestStubAPI` (stub API, in-memory store), `-uiTestSignedIn` (seeded demo session), `-uiTestOffline` (no connectivity).

- [ ] **Step 2: Full verification**

Run: `xcodebuild test -project GerFin.xcodeproj -scheme GerFin -destination 'platform=iOS Simulator,name=iPhone 17' -quiet`
Expected: unit and UI tests pass.

- [ ] **Step 3: Commit**

```bash
git add CLAUDE.md
git commit -m "docs: describe the offline-first data flow"
```
