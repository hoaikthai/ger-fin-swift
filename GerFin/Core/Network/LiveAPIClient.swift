import Foundation

final class LiveAPIClient: APIClient {
    private let baseURL: URL
    private let tokenStore: any TokenStore
    private let session: URLSession
    private let onUnauthorized: @Sendable () async -> Void

    init(
        baseURL: URL,
        tokenStore: any TokenStore,
        session: URLSession = .shared,
        onUnauthorized: @escaping @Sendable () async -> Void
    ) {
        self.baseURL = baseURL
        self.tokenStore = tokenStore
        self.session = session
        self.onUnauthorized = onUnauthorized
    }

    func send<Response>(_ endpoint: Endpoint<Response>) async throws -> Response {
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: makeRequest(for: endpoint))
        } catch let error as URLError {
            throw APIError.network(error.code)
        } catch {
            throw APIError.network(.unknown)
        }

        guard let http = response as? HTTPURLResponse else { throw APIError.invalidResponse }

        switch http.statusCode {
        case 200..<300:
            do {
                return try JSONCoding.makeDecoder().decode(Response.self, from: data)
            } catch {
                throw APIError.decoding(String(describing: error))
            }
        case 401:
            if endpoint.requiresAuth { await onUnauthorized() }
            throw APIError.unauthorized
        default:
            let message = (try? JSONDecoder().decode(ErrorBody.self, from: data))?.message
                ?? HTTPURLResponse.localizedString(forStatusCode: http.statusCode)
            throw APIError.server(status: http.statusCode, message: message)
        }
    }

    func makeRequest<Response>(for endpoint: Endpoint<Response>) -> URLRequest {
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
        if endpoint.requiresAuth, let token = tokenStore.read()?.accessToken, !token.isEmpty {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        return request
    }
}
