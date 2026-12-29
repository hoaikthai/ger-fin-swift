import Foundation

enum FieldError: Equatable, Sendable, CaseIterable {
    case emailRequired
    case emailInvalid
    case passwordRequired
    case passwordTooShort
    case confirmPasswordRequired
    case passwordsDoNotMatch
    case fullNameRequired
    case fullNameTooLong
    case codeRequired
    case codeInvalid

    var message: LocalizedStringResource {
        switch self {
        case .emailRequired: "validation.emailRequired"
        case .emailInvalid: "validation.emailInvalid"
        case .passwordRequired: "validation.passwordRequired"
        case .passwordTooShort: "validation.passwordTooShort"
        case .confirmPasswordRequired: "validation.confirmPasswordRequired"
        case .passwordsDoNotMatch: "validation.passwordsDoNotMatch"
        case .fullNameRequired: "validation.fullNameRequired"
        case .fullNameTooLong: "validation.fullNameTooLong"
        case .codeRequired: "validation.codeRequired"
        case .codeInvalid: "validation.codeInvalid"
        }
    }
}
