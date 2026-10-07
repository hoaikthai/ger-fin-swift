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

    @Test(arguments: ["test@example.com", "user.name@domain.co.uk", "test123@gmail.com", "user+tag@test-domain.org", "  test@example.com  "])
    func acceptsWellFormedEmail(_ email: String) {
        #expect(Validators.email(email) == nil)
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
    func requiresFullName(_ name: String) {
        #expect(Validators.fullName(name) == .fullNameRequired)
    }

    @Test func acceptsFullName() {
        #expect(Validators.fullName("Nguyen Van A") == nil)
    }

    @Test(arguments: FieldError.allCases)
    func everyErrorHasALocalizedMessage(_ error: FieldError) {
        #expect(String(localized: error.message) != error.message.key)
    }
}
