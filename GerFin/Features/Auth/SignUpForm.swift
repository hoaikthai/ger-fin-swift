import SwiftUI

struct SignUpForm: View {
    @Bindable var model: AuthViewModel

    var body: some View {
        VStack(spacing: 16) {
            FormField(
                "auth.fullName", systemImage: "person", text: $model.fullName,
                error: model.fieldErrors[.fullName], identifier: "signUp.fullName",
                contentType: .name
            )
            .onChange(of: model.fullName) { model.clearError(for: .fullName) }

            FormField(
                "common.email", systemImage: "envelope", text: $model.signUpEmail,
                error: model.fieldErrors[.signUpEmail], identifier: "signUp.email",
                contentType: .username, keyboard: .emailAddress
            )
            .onChange(of: model.signUpEmail) { model.clearError(for: .signUpEmail) }

            FormField(
                "common.password", systemImage: "lock", text: $model.signUpPassword,
                error: model.fieldErrors[.signUpPassword], identifier: "signUp.password",
                isSecure: true, contentType: .newPassword
            )
            .onChange(of: model.signUpPassword) { model.clearError(for: .signUpPassword) }

            FormField(
                "auth.confirmPassword", systemImage: "lock", text: $model.confirmPassword,
                error: model.fieldErrors[.confirmPassword], identifier: "signUp.confirmPassword",
                isSecure: true, contentType: .newPassword
            )
            .onChange(of: model.confirmPassword) { model.clearError(for: .confirmPassword) }

            SubmitButton(title: "auth.signUp", isLoading: model.isLoading, identifier: "signUp.submit") {
                Task { await model.submitSignUp() }
            }
            .padding(.top, 8)
        }
    }
}
