import Foundation

enum JSONCoding {
    static let decoder = makeDecoder()

    private static func makeDecoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let container = try decoder.singleValueContainer()
            let string = try container.decode(String.self)
            guard let date = parseDate(string) else {
                throw DecodingError.dataCorruptedError(in: container, debugDescription: "Unrecognised date: \(string)")
            }
            return date
        }
        return decoder
    }

    static func makeEncoder() -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }

    /// Accepts Go `time.Time` JSON (RFC 3339, 0–9 fractional digits, `Z` or `±hh:mm`) and `yyyy-MM-dd`.
    static func parseDate(_ string: String) -> Date? {
        if let range = string.range(of: #"\.\d+"#, options: .regularExpression) {
            guard let fraction = Double("0" + string[range]) else { return nil }
            var whole = string
            whole.removeSubrange(range)
            return parseDate(whole)?.addingTimeInterval(fraction)
        }
        let styles = [Date.ISO8601FormatStyle(), Date.ISO8601FormatStyle(timeZoneSeparator: .colon)]
        for style in styles {
            if let date = try? style.parse(string) { return date }
        }
        return try? Date.ISO8601FormatStyle().year().month().day().parse(string)
    }
}
