import Foundation

enum ImportEndpoints {
    static let fileMimeType = "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet"
    static let timeout: TimeInterval = 120

    static func preview(source: String, file: Data, filename: String, timeZone: String, decisions: ImportDecisions)
        -> Endpoint<ImportPreview>
    {
        endpoint(source: source, step: "preview", file: file, filename: filename, timeZone: timeZone, decisions: decisions)
    }

    static func commit(
        source: String, file: Data, filename: String, timeZone: String, decisions: ImportDecisions, previewToken: String
    ) -> Endpoint<ImportResult> {
        endpoint(
            source: source, step: "commit", file: file, filename: filename, timeZone: timeZone, decisions: decisions,
            previewToken: previewToken)
    }

    private static func endpoint<Response>(
        source: String, step: String, file: Data, filename: String, timeZone: String, decisions: ImportDecisions,
        previewToken: String? = nil
    ) -> Endpoint<Response> {
        var form = MultipartForm()
        form.addField("timeZone", timeZone)
        form.addField("decisions", decisions.jsonString())
        if let previewToken {
            form.addField("previewToken", previewToken)
        }
        form.addFile("file", filename: filename, mimeType: fileMimeType, data: file)
        return Endpoint(
            method: .post, path: "imports/\(source)/\(step)", body: form.body(), contentType: form.contentType, timeout: timeout)
    }
}
