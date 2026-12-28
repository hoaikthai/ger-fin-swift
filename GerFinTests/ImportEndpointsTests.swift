import Foundation
import Testing

@testable import GerFin

struct ImportEndpointsTests {
    private let decisions = ImportDecisions(wallets: ["Cash": .skip])

    private func text(_ data: Data?) throws -> String {
        let data = try #require(data)
        return try #require(String(data: data, encoding: .utf8))
    }

    private func boundary(_ contentType: String?) throws -> String {
        let value = try #require(contentType)
        let prefix = "multipart/form-data; boundary="
        #expect(value.hasPrefix(prefix))
        return String(value.dropFirst(prefix.count))
    }

    @Test func previewIsMultipartPost() throws {
        let endpoint = ImportEndpoints.preview(
            source: "moneylover", file: Data("abc".utf8), filename: "export.xlsx", timeZone: "Asia/Ho_Chi_Minh", decisions: decisions)

        #expect(endpoint.method == .post)
        #expect(endpoint.path == "imports/moneylover/preview")
        #expect(endpoint.timeout == 120)
        #expect(endpoint.requiresAuth)
        let b = try boundary(endpoint.contentType)
        #expect(
            try text(endpoint.body)
                == "--\(b)\r\nContent-Disposition: form-data; name=\"timeZone\"\r\n\r\nAsia/Ho_Chi_Minh\r\n"
                + "--\(b)\r\nContent-Disposition: form-data; name=\"decisions\"\r\n\r\n"
                + #"{"categories":{},"duplicates":{"exceptions":{}},"unpairedLegs":{"exceptions":{}},"wallets":{"Cash":{"skip":{}}}}"#
                + "\r\n"
                + "--\(b)\r\nContent-Disposition: form-data; name=\"file\"; filename=\"export.xlsx\"\r\n"
                + "Content-Type: application/vnd.openxmlformats-officedocument.spreadsheetml.sheet\r\n\r\nabc\r\n"
                + "--\(b)--\r\n")
    }

    @Test func commitAddsPreviewToken() throws {
        let endpoint = ImportEndpoints.commit(
            source: "moneylover", file: Data("abc".utf8), filename: "export.xlsx", timeZone: "UTC", decisions: decisions,
            previewToken: "tok-1")

        #expect(endpoint.method == .post)
        #expect(endpoint.path == "imports/moneylover/commit")
        #expect(endpoint.timeout == 120)
        let b = try boundary(endpoint.contentType)
        let body = try text(endpoint.body)
        #expect(body.contains("--\(b)\r\nContent-Disposition: form-data; name=\"previewToken\"\r\n\r\ntok-1\r\n"))
        #expect(body.contains("name=\"timeZone\"\r\n\r\nUTC\r\n"))
        #expect(body.contains("name=\"file\"; filename=\"export.xlsx\""))
        #expect(body.hasSuffix("abc\r\n--\(b)--\r\n"))
    }
}
