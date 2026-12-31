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

    @Test func demoFeedDecodesPeopleAndDebtEntries() throws {
        let demo = try JSONCoding.decoder.decode(SyncChanges.self, from: Data(StubAPIClient.demoSyncJSON.utf8))
        #expect(demo.changes.people.map(\.name) == ["Anna", "Minh"])
        #expect(demo.changes.debtEntries.count == 3)
        let linked = Set(demo.changes.debtEntries.compactMap(\.transactionId))
        #expect(linked.isSubset(of: Set(demo.changes.transactions.map(\.id))))
        let debtCategories: Set = ["Loan", "Debt repayment", "Debt", "Loan collection"]
        let defaults = demo.changes.categories.filter { $0.isDefault && debtCategories.contains($0.name) }
        #expect(defaults.count == 4)
    }

    @Test func demoImportPreviewMatchesDemoAccount() async throws {
        let api = StubAPIClient()
        let demo = try JSONCoding.decoder.decode(SyncChanges.self, from: Data(StubAPIClient.demoSyncJSON.utf8))
        let account = try #require(demo.changes.accounts.first)

        let preview = try await api.send(
            ImportEndpoints.preview(source: "moneylover", file: Data(), filename: "a.xlsx", timeZone: "UTC", decisions: ImportDecisions()))

        #expect(preview.summary.rowsToImport == 120)
        #expect(preview.summary.lastDate == "2026-10-04")
        #expect(preview.wallets.reduce(0) { $0 + $1.rowCount } == 122)
        let cash = try #require(preview.wallets.first { $0.name == "Cash" })
        #expect(cash.currency == account.currency)
        #expect(cash.choice == .merge(accountId: account.id))
        let trip = try #require(preview.wallets.first { $0.name == "Bangkok trip" })
        #expect(trip.currency == "THB")
        #expect(trip.choice == .create)
        #expect(preview.categories.count == 3)
        #expect(preview.categories.contains { $0.matchId != nil && $0.choice == .existing($0.matchId!) })
        #expect(preview.categories.contains { $0.suggestedParentId != nil && $0.choice == .create(parentId: $0.suggestedParentId) })
        #expect(preview.categories.contains { $0.name == "Other Income" && $0.type == .income })
        #expect(preview.events.count == 1)
        #expect(preview.events.first?.eventId == nil)
        #expect(preview.transfers.sameCurrencyPairs == 4)
        #expect(preview.transfers.crossCurrencyPairs.count == 1)
        #expect(preview.transfers.unpairedLegs.count == 1)
        #expect(preview.duplicates.count == 2)
        #expect(preview.summary.duplicates == 2)
        #expect(preview.invalidRows.map(\.reason) == [.known(.badDate)])
        #expect(preview.summary.invalid == 1)
        #expect(preview.warnings.map(\.code) == [.known(.amountRounded)])
    }

    @Test func demoImportCommitMatchesDemoPreview() async throws {
        let api = StubAPIClient()
        let preview = try await api.send(
            ImportEndpoints.preview(source: "moneylover", file: Data(), filename: "a.xlsx", timeZone: "UTC", decisions: ImportDecisions()))

        let result = try await api.send(
            ImportEndpoints.commit(
                source: "moneylover", file: Data(), filename: "a.xlsx", timeZone: "UTC", decisions: ImportDecisions(),
                previewToken: preview.previewToken))

        #expect(result.accountsCreated == preview.wallets.filter { $0.choice == .create }.count)
        #expect(result.categoriesCreated == preview.categories.filter { $0.matchId == nil }.count)
        #expect(result.eventsCreated == preview.events.filter { $0.eventId == nil }.count)
        #expect(result.transactionsCreated == preview.summary.rowsToImport)
        #expect(result.transfersCreated == preview.transfers.sameCurrencyPairs + preview.transfers.crossCurrencyPairs.count)
        let keptDuplicates = preview.duplicates.filter { $0.choice == .keepExisting }.count
        let skippedLegs = preview.transfers.unpairedLegs.filter { $0.choice == .skip }.count
        #expect(result.skipped == keptDuplicates + skippedLegs)
        #expect(result.skipped == preview.summary.skipped)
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
        #expect(page.changes.transactions.count == 7)
        #expect(page.changes.events.count == 2)
        #expect(page.changes.events.filter(\.isArchived).count == 1)
        #expect(page.changes.transactions.contains { $0.eventId != nil })
        #expect(try await api.send(Endpoints.exchangeRates()).isEmpty)

        let store = try await MainActor.run { try LocalStore(inMemory: true) }
        try await MainActor.run {
            try DemoData.seed(store, now: .now)
            #expect(try store.records(.transaction).count == 7)
            #expect(try store.records(.event).count == 2)
            #expect(try store.state().ownerUserId == "demo-user")
        }
    }
}
