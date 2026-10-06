import Foundation

struct PersonName: Equatable, Sendable {
    let firstName: String
    let lastName: String?

    init(firstName: String, lastName: String?) {
        self.firstName = firstName
        self.lastName = lastName
    }

    /// Splits on the first whitespace run: "Nguyen Van A" → ("Nguyen", "Van A").
    init(fullName: String) {
        let trimmed = fullName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let gap = trimmed.firstIndex(where: \.isWhitespace) else {
            self.init(firstName: trimmed, lastName: nil)
            return
        }
        let rest = trimmed[gap...].trimmingCharacters(in: .whitespacesAndNewlines)
        self.init(firstName: String(trimmed[..<gap]), lastName: rest.isEmpty ? nil : rest)
    }
}
