import SwiftUI

/// Auth gate: replaces Flutter's AuthGuard + go_router redirect.
struct RootView: View {
    let environment: AppEnvironment

    var body: some View {
        Group {
            if environment.session.isAuthenticated {
                DashboardView(model: DashboardViewModel(api: environment.api, session: environment.session))
            } else {
                AuthView(model: AuthViewModel(api: environment.api, coordinator: environment.coordinator))
            }
        }
        .animation(.default, value: environment.session.isAuthenticated)
        .tint(AppColors.primary)
    }
}
