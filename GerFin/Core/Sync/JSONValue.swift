import Foundation

/// Any JSON value. Outbox payloads and push replies stay JSON so one engine serves every entity.
enum JSONValue: Codable, Equatable, Sendable {
    case null
    case bool(Bool)
    case number(Double)
    case string(String)
    case array([JSONValue])
    case object([String: JSONValue])

    init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        if container.decodeNil() {
            self = .null
        } else if let value = try? container.decode(Bool.self) {
            self = .bool(value)
        } else if let value = try? container.decode(Double.self) {
            self = .number(value)
        } else if let value = try? container.decode(String.self) {
            self = .string(value)
        } else if let value = try? container.decode([JSONValue].self) {
            self = .array(value)
        } else {
            self = .object(try container.decode([String: JSONValue].self))
        }
    }

    func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .null: try container.encodeNil()
        case .bool(let value): try container.encode(value)
        case .number(let value): try container.encode(value)
        case .string(let value): try container.encode(value)
        case .array(let value): try container.encode(value)
        case .object(let value): try container.encode(value)
        }
    }

    subscript(key: String) -> JSONValue? {
        if case .object(let object) = self { object[key] } else { nil }
    }

    /// Keys of `other` replace keys of `self`; if either side is not an object, `other` wins.
    func merging(_ other: JSONValue) -> JSONValue {
        guard case .object(var base) = self, case .object(let extra) = other else { return other }
        base.merge(extra) { _, new in new }
        return .object(base)
    }

    static func money(_ amount: Decimal) -> JSONValue {
        .number(amount.doubleValue)
    }

    /// ISO 8601, matching `JSONCoding.makeEncoder()`.
    static func date(_ date: Date) -> JSONValue {
        .string(date.formatted(.iso8601))
    }

    static func encoded(_ value: some Encodable) throws -> JSONValue {
        try decode(from: JSONCoding.makeEncoder().encode(value))
    }

    static func decode(from data: Data) throws -> JSONValue {
        try JSONCoding.makeDecoder().decode(JSONValue.self, from: data)
    }

    func decoded<T: Decodable>(as type: T.Type) throws -> T {
        try JSONCoding.makeDecoder().decode(T.self, from: data())
    }

    func data() throws -> Data {
        try JSONCoding.makeEncoder().encode(self)
    }
}
