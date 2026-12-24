import Foundation

enum APIError: Error, Equatable, Sendable {
    case unauthorized
    case server(status: Int, message: String)
    case network(URLError.Code)
    case decoding(String)
    case invalidResponse

    /// Text shown to the user. `.unauthorized` only surfaces on login; elsewhere the session is cleared.
    var userMessage: String {
        switch self {
        case .unauthorized: String(localized: "errors.invalidCredentials")
        case .server(_, let message): message
        case .network(.timedOut): String(localized: "errors.timeout")
        case .network: String(localized: "errors.connection")
        case .decoding, .invalidResponse: String(localized: "errors.unexpected")
        }
    }
}

extension APIError {
    /// Worth retrying later with backoff: no connection, rate limiting or a server-side failure.
    var isRetryable: Bool {
        switch self {
        case .network: true
        case .server(let status, _): status == 429 || status >= 500
        case .unauthorized, .decoding, .invalidResponse: false
        }
    }
}
