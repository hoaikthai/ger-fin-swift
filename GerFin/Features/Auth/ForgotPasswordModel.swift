import Foundation
import Observation

@MainActor
@Observable
final class ForgotPasswordModel: Identifiable {
    enum Step: Hashable {
        case request
        case reset
        case done
    }

    enum Field: Hashable {
        case email, code, newPassword, confirmPassword
    }

    private(set) var step: Step = .request
    var email: String
    var code = ""
    var newPassword = ""
    var confirmPassword = ""

    private(set) var fieldErrors: [Field: FieldError] = [:]
    var bannerMessage: String?
    var noticeMessage: String?
    private(set) var isLoading = false

    @ObservationIgnored private let api: any APIClient

    init(api: any APIClient, email: String) {
        self.api = api
        self.email = email
    }

    func clearError(for field: Field) {
        fieldErrors[field] = nil
    }

    func submitRequest() async {
        guard !isLoading else { return }
        fieldErrors = Self.collect([.email: Validators.email(email)])
        guard fieldErrors.isEmpty else { return }

        guard await sendCode() else { return }
        step = .reset
    }

    func resendCode() async {
        guard !isLoading, step == .reset else { return }
        guard await sendCode() else { return }
        code = ""
        fieldErrors[.code] = nil
    }

    func submitReset() async {
        guard !isLoading else { return }
        fieldErrors = Self.collect([
            .code: Validators.resetCode(code),
            .newPassword: Validators.newPassword(newPassword),
            .confirmPassword: Validators.confirmPassword(confirmPassword, matching: newPassword),
        ])
        guard fieldErrors.isEmpty else { return }

        let email = Self.trimmed(email)
        let code = Self.trimmed(code)
        let password = newPassword
        let succeeded = await perform {
            do {
                _ = try await self.api.send(Endpoints.resetPassword(email: email, code: code, password: password))
            } catch APIError.server(status: 400, _) {
                throw ResetCodeRejected()
            }
        }
        guard succeeded else { return }
        step = .done
    }

    func changeEmail() {
        step = .request
        code = ""
        fieldErrors = [:]
        bannerMessage = nil
        noticeMessage = nil
    }

    private func sendCode() async -> Bool {
        let email = Self.trimmed(email)
        let succeeded = await perform {
            _ = try await self.api.send(Endpoints.forgotPassword(email: email))
        }
        if succeeded {
            noticeMessage = String(localized: "auth.forgot.codeSent")
        }
        return succeeded
    }

    private func perform(_ work: () async throws -> Void) async -> Bool {
        isLoading = true
        bannerMessage = nil
        noticeMessage = nil
        defer { isLoading = false }
        do {
            try await work()
            return true
        } catch is ResetCodeRejected {
            showBanner(String(localized: "auth.forgot.invalidCode"))
        } catch let error as APIError {
            showBanner(error.userMessage)
        } catch {
            showBanner(String(localized: "errors.unexpected"))
        }
        return false
    }

    private func showBanner(_ message: String) {
        bannerMessage = message
        noticeMessage = nil
    }

    private struct ResetCodeRejected: Error {}

    private static func collect(_ results: [Field: FieldError?]) -> [Field: FieldError] {
        results.compactMapValues { $0 }
    }

    private static func trimmed(_ value: String) -> String {
        value.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
