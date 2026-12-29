import Foundation

enum Validators {
    static let minPasswordLength = 8
    static let maxNameLength = 100
    static let maxNamePartLength = 50
    static let maxDescriptionLength = 255

    static func nameLengthError(_ value: String) -> String? {
        value.count > maxNameLength ? String(localized: "validation.name.tooLong") : nil
    }

    static func descriptionLengthError(_ value: String) -> String? {
        value.count > maxDescriptionLength ? String(localized: "validation.description.tooLong") : nil
    }

    static func email(_ value: String) -> FieldError? {
        let email = value.trimmingCharacters(in: .whitespacesAndNewlines)
        if email.isEmpty { return .emailRequired }
        if email.contains("..") { return .emailInvalid }
        let pattern = /[a-zA-Z0-9._+-]+@[a-zA-Z0-9.-]+\.[a-zA-Z]{2,}/
        return email.wholeMatch(of: pattern) == nil ? .emailInvalid : nil
    }

    static func loginPassword(_ value: String) -> FieldError? {
        value.isEmpty ? .passwordRequired : nil
    }

    static func newPassword(_ value: String) -> FieldError? {
        if value.isEmpty { return .passwordRequired }
        return value.count < minPasswordLength ? .passwordTooShort : nil
    }

    static func confirmPassword(_ confirmation: String, matching password: String) -> FieldError? {
        if confirmation.isEmpty { return .confirmPasswordRequired }
        return confirmation == password ? nil : .passwordsDoNotMatch
    }

    static func resetCode(_ value: String) -> FieldError? {
        let code = value.trimmingCharacters(in: .whitespacesAndNewlines)
        if code.isEmpty { return .codeRequired }
        let pattern = /[0-9]{6}/
        return code.wholeMatch(of: pattern) == nil ? .codeInvalid : nil
    }

    static func fullName(_ value: String) -> FieldError? {
        guard !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return .fullNameRequired }
        let name = PersonName(fullName: value)
        let tooLong = name.firstName.count > maxNamePartLength || (name.lastName?.count ?? 0) > maxNamePartLength
        return tooLong ? .fullNameTooLong : nil
    }
}
