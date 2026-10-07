import Foundation

enum Endpoints {
    static func login(email: String, password: String) -> Endpoint<LoginResponse> {
        Endpoint(method: .post, path: "auth/login",
                 body: encode(LoginRequest(email: email, password: password)), requiresAuth: false)
    }

    static func register(email: String, password: String, name: PersonName) -> Endpoint<RegisteredUser> {
        let request = RegisterRequest(email: email, password: password,
                                      firstName: name.firstName, lastName: name.lastName)
        return Endpoint(method: .post, path: "auth/register", body: encode(request), requiresAuth: false)
    }

    static func netWorth() -> Endpoint<NetWorth> {
        Endpoint(method: .get, path: "reports/net-worth")
    }

    /// Server defaults the range to the 1st of the current month → today.
    static func cashFlow() -> Endpoint<CashFlow> {
        Endpoint(method: .get, path: "reports/cash-flow")
    }

    /// Server defaults to the current month/year instances.
    static func budgets() -> Endpoint<[Budget]> {
        Endpoint(method: .get, path: "budgets")
    }

    static func budget(id: String) -> Endpoint<BudgetDetail> {
        Endpoint(method: .get, path: "budgets/\(id)")
    }

    /// Ordered newest first by the server.
    static func monthTransactions() -> Endpoint<[Transaction]> {
        Endpoint(method: .get, path: "transactions", queryItems: [URLQueryItem(name: "period", value: "month")])
    }

    private static func encode(_ value: some Encodable) -> Data? {
        try? JSONCoding.makeEncoder().encode(value)
    }
}
