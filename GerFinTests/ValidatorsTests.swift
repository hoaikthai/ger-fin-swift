import Testing

@testable import GerFin

struct ValidatorsTests {
    @Test(arguments: ["", "   "])
    func requiresEmail(_ email: String) {
        #expect(Validators.email(email) == .emailRequired)
    }

    @Test(arguments: ["invalid-email", "invalid@", "@invalid.com", "invalid..email@test.com", "invalid email@test.com"])
    func rejectsMalformedEmail(_ email: String) {
        #expect(Validators.email(email) == .emailInvalid)
    }

    @Test(arguments: [
        "test@example.com", "user.name@domain.co.uk", "test123@gmail.com", "user+tag@test-domain.org", "  test@example.com  ",
    ])
    func acceptsWellFormedEmail(_ email: String) {
        #expect(Validators.email(email) == nil)
    }

    @Test func limitsNameAndDescriptionLength() {
        #expect(Validators.maxNameLength == 100)
        #expect(Validators.maxDescriptionLength == 255)
        #expect(Validators.nameLengthError(String(repeating: "a", count: 100)) == nil)
        #expect(Validators.nameLengthError(String(repeating: "a", count: 101)) == "Name must be 100 characters or fewer")
        #expect(Validators.descriptionLengthError(String(repeating: "é", count: 255)) == nil)
        #expect(Validators.descriptionLengthError(String(repeating: "👨‍👩‍👧", count: 255)) == nil)
        #expect(Validators.descriptionLengthError(String(repeating: "a", count: 256)) == "Description must be 255 characters or fewer")
    }

    @Test func loginPasswordOnlyRequiresSomething() {
        #expect(Validators.loginPassword("") == .passwordRequired)
        #expect(Validators.loginPassword("1") == nil)
    }

    @Test func newPasswordNeedsSixCharacters() {
        #expect(Validators.newPassword("") == .passwordRequired)
        #expect(Validators.newPassword("1234567") == .passwordTooShort)
        #expect(Validators.newPassword("12345678") == nil)
    }

    @Test func confirmPasswordMustMatch() {
        #expect(Validators.confirmPassword("", matching: "password") == .confirmPasswordRequired)
        #expect(Validators.confirmPassword("password2", matching: "password1") == .passwordsDoNotMatch)
        #expect(Validators.confirmPassword("password", matching: "password") == nil)
    }

    @Test(arguments: ["", "   "])
    func requiresResetCode(_ code: String) {
        #expect(Validators.resetCode(code) == .codeRequired)
    }

    @Test(arguments: ["12345", "1234567", "abcdef", "12345a", "12 456", "١٢٣٤٥٦"])
    func rejectsMalformedResetCode(_ code: String) {
        #expect(Validators.resetCode(code) == .codeInvalid)
    }

    @Test(arguments: ["123456", "  123456  ", "000000"])
    func acceptsSixDigitResetCode(_ code: String) {
        #expect(Validators.resetCode(code) == nil)
    }

    @Test(arguments: ["", "   "])
    func requiresFullName(_ name: String) {
        #expect(Validators.fullName(name) == .fullNameRequired)
    }

    @Test func limitsEachNamePartToFiftyCharacters() {
        let fifty = String(repeating: "a", count: 50)
        let tooLong = String(repeating: "a", count: 51)
        #expect(Validators.fullName("\(fifty) \(fifty)") == nil)
        #expect(Validators.fullName("\(tooLong) Van") == .fullNameTooLong)
        #expect(Validators.fullName("Nguyen \(tooLong)") == .fullNameTooLong)
        #expect(Validators.fullName(tooLong) == .fullNameTooLong)
        #expect(FieldError.fullNameTooLong.message.key == "validation.fullNameTooLong")
        #expect(String(localized: FieldError.fullNameTooLong.message) == "Each part of your name must be 50 characters or fewer")
    }

    @Test func acceptsFullName() {
        #expect(Validators.fullName("Nguyen Van A") == nil)
    }

    @Test(arguments: FieldError.allCases)
    func everyErrorHasALocalizedMessage(_ error: FieldError) {
        #expect(String(localized: error.message) != error.message.key)
    }
}
