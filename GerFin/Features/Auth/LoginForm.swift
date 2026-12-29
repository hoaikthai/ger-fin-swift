import SwiftUI

struct LoginForm: View {
    @Bindable var model: AuthViewModel

    var body: some View {
        VStack(spacing: 16) {
            FormField(
                "common.email", systemImage: "envelope", text: $model.loginEmail,
                error: model.fieldErrors[.loginEmail], identifier: "login.email",
                contentType: .username, keyboard: .emailAddress
            )
            .onChange(of: model.loginEmail) { model.clearError(for: .loginEmail) }

            FormField(
                "common.password", systemImage: "lock", text: $model.loginPassword,
                error: model.fieldErrors[.loginPassword], identifier: "login.password",
                isSecure: true, contentType: .password
            )
            .onChange(of: model.loginPassword) { model.clearError(for: .loginPassword) }

            SubmitButton(title: "auth.login", isLoading: model.isLoading, identifier: "login.submit") {
                Task { await model.submitLogin() }
            }
            .padding(.top, 8)

            Button("auth.forgotPassword") { model.isForgotPasswordPresented = true }
                .foregroundStyle(AppColors.primary)
                .disabled(model.isLoading)
                .accessibilityIdentifier("login.forgotPassword")
        }
    }
}
