import Foundation

/// Sends an endpoint and decodes its response. Every error thrown is an `APIError`.
protocol APIClient: Sendable {
    func send<Response>(_ endpoint: Endpoint<Response>) async throws -> Response
}
