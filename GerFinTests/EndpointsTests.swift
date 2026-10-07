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
}
