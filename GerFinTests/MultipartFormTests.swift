import Foundation
import Testing

@testable import GerFin

struct MultipartFormTests {
    @Test func bodyHasFieldsAndFile() {
        var form = MultipartForm(boundary: "B0")
        form.addField("timeZone", "Asia/Ho_Chi_Minh")
        form.addFile("file", filename: "export.xlsx", mimeType: "application/x-test", data: Data([0x01, 0x02, 0x03]))

        var expected = Data(
            ("--B0\r\nContent-Disposition: form-data; name=\"timeZone\"\r\n\r\nAsia/Ho_Chi_Minh\r\n"
                + "--B0\r\nContent-Disposition: form-data; name=\"file\"; filename=\"export.xlsx\"\r\n"
                + "Content-Type: application/x-test\r\n\r\n").utf8)
        expected.append(contentsOf: [0x01, 0x02, 0x03])
        expected.append(Data("\r\n--B0--\r\n".utf8))

        #expect(form.body() == expected)
        #expect(form.contentType == "multipart/form-data; boundary=B0")
    }

    @Test func emptyFormHasOnlyClosingBoundary() {
        #expect(MultipartForm(boundary: "B0").body() == Data("--B0--\r\n".utf8))
    }

    @Test func quotesAndLineBreaksInNamesAreEscaped() throws {
        var form = MultipartForm(boundary: "B0")
        form.addFile("file", filename: "my \"best\"\r\n.xlsx", mimeType: "application/x-test", data: Data())

        let text = try #require(String(data: form.body(), encoding: .utf8))
        #expect(text.contains("filename=\"my %22best%22%0D%0A.xlsx\"\r\n"))
    }

    @Test func defaultBoundaryIsUnique() {
        #expect(MultipartForm().contentType != MultipartForm().contentType)
        #expect(MultipartForm().contentType.hasPrefix("multipart/form-data; boundary=GerFin-"))
    }
}
