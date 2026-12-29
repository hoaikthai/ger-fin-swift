import Foundation
import Observation

@MainActor
@Observable
final class AuthViewModel {
    enum Mode: Hashable {
        case login
        case signUp
    }

    enum Field: Hashable {
        case loginEmail, loginPassword
        case fullName, signUpEmail, signUpPassword, confirmPassword
    }

    var mode: Mode = .login {
        didSet {
            guard mode != oldValue else { return }
            fieldErrors = [:]
            bannerMessage = nil
        }
    }

    var loginEmail = ""
    var loginPassword = ""
    var fullName = ""
    var signUpEmail = ""
    var signUpPassword = ""
    var confirmPassword = ""

    private(set) var fieldErrors: [Field: FieldError] = [:]
    var bannerMessage: String?
    private(set) var isLoading = false
    var isForgotPasswordPresented = false

    @ObservationIgnored private let api: any APIClient
    @ObservationIgnored private let coordinator: SessionCoordinator

    init(api: any APIClient, coordinator: SessionCoordinator) {
        self.api = api
        self.coordinator = coordinator
    }

    func clearError(for field: Field) {
        fieldErrors[field] = nil
    }

    func makeForgotPasswordModel() -> ForgotPasswordModel {
        ForgotPasswordModel(api: api, email: Self.trimmed(loginEmail))
    }

    func finishPasswordReset(email: String) {
        mode = .login
        loginEmail = Self.trimmed(email)
        loginPassword = ""
        fieldErrors = [:]
        bannerMessage = nil
        isForgotPasswordPresented = false
    }

    func submitLogin() async {
        guard !isLoading else { return }
        fieldErrors = Self.collect([
            .loginEmail: Validators.email(loginEmail),
            .loginPassword: Validators.loginPassword(loginPassword),
        ])
        guard fieldErrors.isEmpty else { return }

        let email = Self.trimmed(loginEmail)
        let password = loginPassword
        await perform {
            try await self.logIn(email: email, password: password)
        }
    }

    func submitSignUp() async {
        guard !isLoading else { return }
        fieldErrors = Self.collect([
            .fullName: Validators.fullName(fullName),
            .signUpEmail: Validators.email(signUpEmail),
            .signUpPassword: Validators.newPassword(signUpPassword),
            .confirmPassword: Validators.confirmPassword(confirmPassword, matching: signUpPassword),
        ])
        guard fieldErrors.isEmpty else { return }

        let email = Self.trimmed(signUpEmail)
        let password = signUpPassword
        let name = PersonName(fullName: fullName)
        await perform {
            _ = try await self.api.send(Endpoints.register(email: email, password: password, name: name))
            try await self.logIn(email: email, password: password)
        }
    }

    private func logIn(email: String, password: String) async throws {
        let response = try await api.send(Endpoints.login(email: email, password: password))
        try await coordinator.signIn(with: response)
    }

    private func perform(_ work: () async throws -> Void) async {
        isLoading = true
        bannerMessage = nil
        defer { isLoading = false }
        do {
            try await work()
        } catch let error as APIError {
            bannerMessage = error.userMessage
        } catch {
            bannerMessage = String(localized: "errors.unexpected")
        }
    }

    private static func collect(_ results: [Field: FieldError?]) -> [Field: FieldError] {
        results.compactMapValues { $0 }
    }

    private static func trimmed(_ value: String) -> String {
        value.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
