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
        case .server(let status, _): Self.message(forStatus: status)
        case .network(.timedOut): String(localized: "errors.timeout")
        case .network: String(localized: "errors.connection")
        case .decoding, .invalidResponse: String(localized: "errors.unexpected")
        }
    }
}

extension APIError {
    var serverMessage: String? {
        if case .server(_, let message) = self { message } else { nil }
    }

    static func message(forStatus status: Int) -> String {
        switch status {
        case 400, 422: String(localized: "errors.rejected")
        case 403: String(localized: "errors.forbidden")
        case 404: String(localized: "errors.notFound")
        case 409: String(localized: "errors.conflict")
        case 410: String(localized: "errors.gone")
        case 429: String(localized: "errors.tooManyRequests")
        case 500...: String(localized: "errors.server")
        default: String(localized: "errors.unexpected")
        }
    }

    /// Worth retrying later with backoff: no connection, rate limiting or a server-side failure.
    var isRetryable: Bool {
        switch self {
        case .network: true
        case .server(let status, _): status == 429 || status >= 500
        case .unauthorized, .decoding, .invalidResponse: false
        }
    }
}
