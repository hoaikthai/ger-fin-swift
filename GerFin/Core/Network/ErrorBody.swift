import Foundation

/// Error payload from ger_fin_api: `{statusCode, message: String | [String], error}`.
struct ErrorBody: Decodable, Sendable {
    let message: String

    private enum CodingKeys: String, CodingKey { case message }

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        if let single = try? container.decode(String.self, forKey: .message) {
            message = single
        } else {
            message = try container.decode([String].self, forKey: .message).joined(separator: "\n")
        }
    }
}
