import SwiftUI

struct ForgotPasswordView: View {
    @Bindable var model: ForgotPasswordModel
    let onFinish: (String) -> Void

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    if let message = model.bannerMessage {
                        ErrorBanner(message: message) { model.bannerMessage = nil }
                    }
                    if let notice = model.noticeMessage {
                        Text(notice)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .accessibilityIdentifier("forgot.notice")
                    }
                    switch model.step {
                    case .request: requestStep
                    case .reset: resetStep
                    case .done: doneStep
                    }
                }
                .padding(24)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(AppColors.background)
            .navigationTitle("auth.forgot.title")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("common.cancel") { dismiss() }
                        .accessibilityIdentifier("forgot.cancel")
                }
            }
        }
        .interactiveDismissDisabled(model.isLoading)
    }

    private var requestStep: some View {
        VStack(spacing: 16) {
            Text("auth.forgot.intro")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)

            FormField(
                "common.email", systemImage: "envelope", text: $model.email,
                error: model.fieldErrors[.email], identifier: "forgot.email",
                contentType: .username, keyboard: .emailAddress
            )
            .onChange(of: model.email) { model.clearError(for: .email) }

            SubmitButton(title: "auth.forgot.sendCode", isLoading: model.isLoading, identifier: "forgot.sendCode") {
                Task { await model.submitRequest() }
            }
            .padding(.top, 8)
        }
    }

    private var resetStep: some View {
        VStack(spacing: 16) {
            Text(model.email.trimmingCharacters(in: .whitespacesAndNewlines))
                .font(.subheadline.weight(.semibold))
                .frame(maxWidth: .infinity, alignment: .leading)

            FormField(
                "auth.forgot.codeLabel", systemImage: "number", text: $model.code,
                error: model.fieldErrors[.code], identifier: "forgot.code",
                contentType: .oneTimeCode, keyboard: .numberPad
            )
            .onChange(of: model.code) { model.clearError(for: .code) }

            FormField(
                "auth.forgot.newPassword", systemImage: "lock", text: $model.newPassword,
                error: model.fieldErrors[.newPassword], identifier: "forgot.newPassword",
                isSecure: true, contentType: .newPassword
            )
            .onChange(of: model.newPassword) { model.clearError(for: .newPassword) }

            FormField(
                "auth.forgot.confirmPassword", systemImage: "lock", text: $model.confirmPassword,
                error: model.fieldErrors[.confirmPassword], identifier: "forgot.confirmPassword",
                isSecure: true, contentType: .newPassword
            )
            .onChange(of: model.confirmPassword) { model.clearError(for: .confirmPassword) }

            SubmitButton(title: "auth.forgot.submit", isLoading: model.isLoading, identifier: "forgot.submit") {
                Task { await model.submitReset() }
            }
            .padding(.top, 8)

            Button("auth.forgot.resend") {
                Task { await model.resendCode() }
            }
            .foregroundStyle(AppColors.primary)
            .disabled(model.isLoading)
            .accessibilityIdentifier("forgot.resend")

            Button("auth.forgot.changeEmail") { model.changeEmail() }
                .foregroundStyle(AppColors.primary)
                .disabled(model.isLoading)
                .accessibilityIdentifier("forgot.changeEmail")
        }
    }

    private var doneStep: some View {
        VStack(spacing: 16) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 56))
                .foregroundStyle(AppColors.primary)
                .accessibilityHidden(true)
            Text("auth.forgot.doneTitle")
                .font(.title2.bold())
            Text("auth.forgot.doneMessage")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)

            SubmitButton(title: "auth.forgot.backToLogin", isLoading: false, identifier: "forgot.done") {
                onFinish(model.email.trimmingCharacters(in: .whitespacesAndNewlines))
                dismiss()
            }
            .padding(.top, 8)
        }
        .padding(.top, 24)
    }
}

#Preview {
    ForgotPasswordView(model: ForgotPasswordModel(api: StubAPIClient(), email: "demo@gerfin.app")) { _ in }
}
