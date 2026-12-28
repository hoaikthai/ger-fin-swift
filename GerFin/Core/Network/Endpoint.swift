import Foundation

enum HTTPMethod: String, Sendable {
    case get = "GET"
    case post = "POST"
    case patch = "PATCH"
    case delete = "DELETE"
}

/// A request description; `path` is relative to the API base URL (which already contains `/api/v1`).
struct Endpoint<Response: Decodable & Sendable>: Sendable {
    let method: HTTPMethod
    let path: String
    var queryItems: [URLQueryItem] = []
    var body: Data? = nil
    var requiresAuth = true
    var contentType: String? = nil
    var timeout: TimeInterval = 30
}
