import Foundation

final class LiveAPIClient: APIClient {
    private let baseURL: URL
    private let tokens: any AccessTokenProvider
    private let session: URLSession
    private let appVersion: String?

    init(baseURL: URL, tokens: any AccessTokenProvider, session: URLSession = .shared, appVersion: String? = nil) {
        self.appVersion = appVersion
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
        let fresh = try await tokens.refreshAfterUnauthorized(rejected: token)
        let (retryData, retryResponse) = try await perform(endpoint, token: fresh)
        return try decode(endpoint, data: retryData, response: retryResponse)
    }

    func makeRequest<Response>(for endpoint: Endpoint<Response>, token: String?) -> URLRequest {
        var url = baseURL.appending(path: endpoint.path)
        if !endpoint.queryItems.isEmpty {
            url.append(queryItems: endpoint.queryItems)
        }
        var request = URLRequest(url: url, timeoutInterval: endpoint.timeout)
        request.httpMethod = endpoint.method.rawValue
        request.httpBody = endpoint.body
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if endpoint.body != nil {
            request.setValue(endpoint.contentType ?? "application/json", forHTTPHeaderField: "Content-Type")
        }
        if let appVersion, !appVersion.isEmpty {
            request.setValue(appVersion, forHTTPHeaderField: "X-App-Version")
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
                return try JSONCoding.decoder.decode(Response.self, from: data)
            } catch {
                throw APIError.decoding(String(describing: error))
            }
        case 401:
            throw APIError.unauthorized
        default:
            let message =
                (try? JSONDecoder().decode(ErrorBody.self, from: data))?.message
                ?? HTTPURLResponse.localizedString(forStatusCode: response.statusCode)
            throw APIError.server(status: response.statusCode, message: message)
        }
    }
}
