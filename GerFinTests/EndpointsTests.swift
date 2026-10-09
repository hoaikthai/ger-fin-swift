import Foundation
import Testing
@testable import GerFin

struct EndpointsTests {
    private func jsonBody(_ data: Data?) throws -> [String: String] {
        let object = try JSONSerialization.jsonObject(with: try #require(data))
        return try #require(object as? [String: String])
    }

    @Test func loginIsUnauthenticatedPost() throws {
        let endpoint = Endpoints.login(email: "a@b.co", password: "secret")
        #expect(endpoint.method == .post)
        #expect(endpoint.path == "auth/login")
        #expect(endpoint.requiresAuth == false)
        #expect(try jsonBody(endpoint.body) == ["email": "a@b.co", "password": "secret"])
    }

    @Test func registerSendsSplitName() throws {
        let endpoint = Endpoints.register(email: "a@b.co", password: "secret", name: PersonName(fullName: "Nguyen Van A"))
        #expect(endpoint.path == "auth/register")
        #expect(endpoint.requiresAuth == false)
        #expect(try jsonBody(endpoint.body) == ["email": "a@b.co", "password": "secret", "firstName": "Nguyen", "lastName": "Van A"])
    }

    @Test func registerOmitsMissingLastName() throws {
        let endpoint = Endpoints.register(email: "a@b.co", password: "secret", name: PersonName(fullName: "Hoai"))
        #expect(try jsonBody(endpoint.body).keys.contains("lastName") == false)
    }

    @Test func dashboardEndpointsAreAuthenticatedGets() {
        #expect(Endpoints.netWorth().path == "reports/net-worth")
        #expect(Endpoints.cashFlow().path == "reports/cash-flow")
        #expect(Endpoints.budgets().path == "budgets")
        #expect(Endpoints.budget(id: "b1").path == "budgets/b1")
        let transactions = Endpoints.monthTransactions()
        #expect(transactions.path == "transactions")
        #expect(transactions.queryItems == [URLQueryItem(name: "period", value: "month")])
        #expect([Endpoints.netWorth().requiresAuth, transactions.requiresAuth, Endpoints.budget(id: "x").requiresAuth] == [true, true, true])
        #expect(transactions.method == .get)
    }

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
}
