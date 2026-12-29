import SwiftUI

struct AuthView: View {
    @State private var model: AuthViewModel
    @State private var forgotPasswordModel: ForgotPasswordModel?

    init(model: AuthViewModel) {
        _model = State(initialValue: model)
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                VStack(spacing: 8) {
                    Text("common.appTitle")
                        .font(.largeTitle.bold())
                        .foregroundStyle(AppColors.primary)
                    Text("common.subtitle")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .padding(.top, 40)

                Picker("auth.mode", selection: $model.mode) {
                    Text("auth.login").tag(AuthViewModel.Mode.login)
                    Text("auth.signUp").tag(AuthViewModel.Mode.signUp)
                }
                .pickerStyle(.segmented)
                .disabled(model.isLoading)

                if let message = model.bannerMessage {
                    ErrorBanner(message: message) { model.bannerMessage = nil }
                }

                switch model.mode {
                case .login: LoginForm(model: model)
                case .signUp: SignUpForm(model: model)
                }
            }
            .padding(24)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(AppColors.background)
        .onChange(of: model.isForgotPasswordPresented) { _, isPresented in
            forgotPasswordModel = isPresented ? model.makeForgotPasswordModel() : nil
        }
        .sheet(item: $forgotPasswordModel, onDismiss: closeForgotPassword) { forgotModel in
            ForgotPasswordView(model: forgotModel) { email in
                model.finishPasswordReset(email: email)
            }
        }
    }

    private func closeForgotPassword() {
        model.isForgotPasswordPresented = false
    }
}

#Preview {
    let session = SessionStore(tokenStore: InMemoryTokenStore())
    let api = StubAPIClient()
    // try! is acceptable in previews only.
    return AuthView(
        model: AuthViewModel(
            api: api,
            coordinator: SessionCoordinator(
                api: api, session: session,
                store: try! LocalStore(inMemory: true))))
}
