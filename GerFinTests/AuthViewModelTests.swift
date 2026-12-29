import Foundation
import Testing

@testable import GerFin

@MainActor
struct AuthViewModelTests {
    private let api: StubAPIClient
    private let store: InMemoryTokenStore
    private let session: SessionStore
    private let model: AuthViewModel

    init() throws {
        let api = StubAPIClient()
        let store = InMemoryTokenStore()
        let session = SessionStore(tokenStore: store)
        self.api = api
        self.store = store
        self.session = session
        let coordinator = SessionCoordinator(api: api, session: session, store: try Fixtures.store())
        self.model = AuthViewModel(api: api, coordinator: coordinator)
    }

    private func body(of request: StubAPIClient.Request) throws -> [String: String] {
        let object = try JSONSerialization.jsonObject(with: try #require(request.body))
        return try #require(object as? [String: String])
    }

    @Test func loginValidationBlocksRequest() async {
        await model.submitLogin()
        #expect(model.fieldErrors == [.loginEmail: .emailRequired, .loginPassword: .passwordRequired])
        #expect(api.requests.isEmpty)
    }

    @Test func loginSuccessAuthenticatesWithTrimmedEmail() async throws {
        model.loginEmail = "  demo@gerfin.app "
        model.loginPassword = "secret"

        await model.submitLogin()

        #expect(session.isAuthenticated)
        #expect(store.read()?.accessToken == "demo-token")
        #expect(store.read()?.refreshToken == "demo-refresh")
        #expect(model.isLoading == false)
        #expect(model.bannerMessage == nil)
        #expect(try body(of: try #require(api.requests.first)) == ["email": "demo@gerfin.app", "password": "secret"])
    }

    @Test func loginUnauthorizedShowsInvalidCredentials() async {
        api.setReply(.failure(.unauthorized), for: "auth/login")
        model.loginEmail = "demo@gerfin.app"
        model.loginPassword = "wrong"

        await model.submitLogin()

        #expect(model.bannerMessage == "Invalid email or password")
        #expect(session.isAuthenticated == false)
        #expect(model.isLoading == false)
    }

    @Test func loginTimeoutShowsConnectionMessage() async {
        api.setReply(.failure(.network(.timedOut)), for: "auth/login")
        model.loginEmail = "demo@gerfin.app"
        model.loginPassword = "pw"

        await model.submitLogin()

        #expect(model.bannerMessage == "Connection timeout. Please check your internet connection.")
    }

    @Test func signUpRejectsOverlongNamePartWithoutCallingApi() async {
        model.fullName = String(repeating: "a", count: 51)
        model.signUpEmail = "a@gerfin.app"
        model.signUpPassword = "secret12"
        model.confirmPassword = "secret12"

        await model.submitSignUp()

        #expect(model.fieldErrors == [.fullName: .fullNameTooLong])
        #expect(api.requests.isEmpty)
    }

    @Test func signUpValidationReportsEveryField() async {
        model.signUpEmail = "bad"
        model.signUpPassword = "1234567"
        model.confirmPassword = "1234568"

        await model.submitSignUp()

        #expect(
            model.fieldErrors == [
                .fullName: .fullNameRequired,
                .signUpEmail: .emailInvalid,
                .signUpPassword: .passwordTooShort,
                .confirmPassword: .passwordsDoNotMatch,
            ])
        #expect(api.requests.isEmpty)
    }

    @Test func signUpRegistersThenLogsIn() async throws {
        model.fullName = "Nguyen Van A"
        model.signUpEmail = "a@gerfin.app"
        model.signUpPassword = "secret12"
        model.confirmPassword = "secret12"

        await model.submitSignUp()

        #expect(api.requests.map(\.path) == ["auth/register", "auth/login", "users/me"])
        #expect(
            try body(of: api.requests[0]) == ["email": "a@gerfin.app", "password": "secret12", "firstName": "Nguyen", "lastName": "Van A"])
        #expect(try body(of: api.requests[1]) == ["email": "a@gerfin.app", "password": "secret12"])
        #expect(session.isAuthenticated)
    }

    @Test func signUpAcceptsMessageOnlyRegisterReplyThenLoginUnauthorizedShowsInvalidCredentials() async {
        api.setReply(.json(#"{"message":"If this email is not already registered, an account has been created."}"#), for: "auth/register")
        api.setReply(.failure(.unauthorized), for: "auth/login")
        model.fullName = "A"
        model.signUpEmail = "a@gerfin.app"
        model.signUpPassword = "secret12"
        model.confirmPassword = "secret12"

        await model.submitSignUp()

        #expect(api.requests.map(\.path) == ["auth/register", "auth/login"])
        #expect(model.bannerMessage == "Invalid email or password")
        #expect(session.isAuthenticated == false)
    }

    @Test func signUpConflictShowsLocalizedMessageAndSkipsLogin() async {
        api.setReply(.failure(.server(status: 409, message: "email already exists")), for: "auth/register")
        model.fullName = "A"
        model.signUpEmail = "a@gerfin.app"
        model.signUpPassword = "secret12"
        model.confirmPassword = "secret12"

        await model.submitSignUp()

        #expect(model.bannerMessage == "This conflicts with existing data")
        #expect(api.requests.map(\.path) == ["auth/register"])
        #expect(session.isAuthenticated == false)
    }

    @Test func switchingModeClearsErrorsAndBanner() async {
        await model.submitLogin()
        model.bannerMessage = "x"

        model.mode = .signUp

        #expect(model.fieldErrors.isEmpty)
        #expect(model.bannerMessage == nil)
    }

    @Test func clearErrorRemovesOnlyThatField() async {
        await model.submitLogin()
        model.clearError(for: .loginEmail)
        #expect(model.fieldErrors == [.loginPassword: .passwordRequired])
    }

    @Test func forgotPasswordIsNotPresentedInitially() {
        #expect(model.isForgotPasswordPresented == false)
    }

    @Test func makeForgotPasswordModelPrefillsLoginEmail() {
        model.loginEmail = "demo@gerfin.app"

        let forgot = model.makeForgotPasswordModel()

        #expect(forgot.email == "demo@gerfin.app")
        #expect(forgot.step == .request)
    }

    @Test func finishPasswordResetPreparesLogin() {
        model.loginEmail = "old@gerfin.app"
        model.loginPassword = "old-secret"
        model.bannerMessage = "x"
        model.isForgotPasswordPresented = true

        model.finishPasswordReset(email: " new@gerfin.app ")

        #expect(model.loginEmail == "new@gerfin.app")
        #expect(model.loginPassword.isEmpty)
        #expect(model.bannerMessage == nil)
        #expect(model.mode == .login)
        #expect(model.isForgotPasswordPresented == false)
    }
}
