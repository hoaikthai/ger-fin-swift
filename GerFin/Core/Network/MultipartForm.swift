import Foundation

struct MultipartForm: Sendable {
    private let boundary: String
    private var parts = Data()

    init(boundary: String = "GerFin-" + UUID().uuidString) {
        self.boundary = boundary
    }

    var contentType: String { "multipart/form-data; boundary=\(boundary)" }

    mutating func addField(_ name: String, _ value: String) {
        appendHeader("Content-Disposition: form-data; name=\"\(Self.escaped(name))\"\r\n")
        parts.append(Data(value.utf8))
        parts.append(Data("\r\n".utf8))
    }

    mutating func addFile(_ name: String, filename: String, mimeType: String, data: Data) {
        appendHeader(
            "Content-Disposition: form-data; name=\"\(Self.escaped(name))\"; filename=\"\(Self.escaped(filename))\"\r\n"
                + "Content-Type: \(mimeType)\r\n")
        parts.append(data)
        parts.append(Data("\r\n".utf8))
    }

    func body() -> Data {
        parts + Data("--\(boundary)--\r\n".utf8)
    }

    private mutating func appendHeader(_ header: String) {
        parts.append(Data("--\(boundary)\r\n\(header)\r\n".utf8))
    }

    private static func escaped(_ value: String) -> String {
        value
            .replacingOccurrences(of: "\"", with: "%22")
            .replacingOccurrences(of: "\r", with: "%0D")
            .replacingOccurrences(of: "\n", with: "%0A")
    }
}
