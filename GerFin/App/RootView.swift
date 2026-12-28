import SwiftUI

/// Auth gate plus app-wide sync triggers (design §6.1).
struct RootView: View {
    static let periodicSync: Duration = .seconds(300)

    let environment: AppEnvironment
    @Environment(\.scenePhase) private var scenePhase

    private func appCalendar() -> Calendar {
        _ = environment.reader.revision
        return environment.reader.appCalendar()
    }

    var body: some View {
        @Bindable var session = environment.session
        Group {
            if session.isAuthenticated {
                let calendar = appCalendar()
                DashboardView(
                    model: DashboardViewModel(
                        reader: environment.reader, engine: environment.engine,
                        coordinator: environment.coordinator),
                    failedChanges: FailedChangesModel(reader: environment.reader, writer: environment.writer),
                    screens: TransactionScreens(
                        reader: environment.reader, repository: environment.transactions,
                        recurring: environment.recurring),
                    accountScreens: AccountScreens(reader: environment.reader, repository: environment.accounts),
                    categoryScreens: CategoryScreens(
                        reader: environment.reader, categories: environment.categories,
                        settings: environment.settings),
                    budgetScreens: BudgetScreens(reader: environment.reader, budgets: environment.budgets),
                    recurringScreens: RecurringScreens(reader: environment.reader, recurring: environment.recurring),
                    eventScreens: EventScreens(
                        reader: environment.reader, events: environment.events,
                        transactionScreens: TransactionScreens(
                            reader: environment.reader, repository: environment.transactions,
                            recurring: environment.recurring)),
                    settingsScreens: SettingsScreens(
                        reader: environment.reader, settings: environment.settings,
                        imports: ImportScreens(environment: environment)),
                    signIn: { environment.session.needsSignIn = true }
                )
                .environment(\.calendar, calendar)
            } else {
                AuthView(model: AuthViewModel(api: environment.api, coordinator: environment.coordinator))
            }
        }
        .animation(.default, value: session.isAuthenticated)
        .tint(AppColors.primary)
        .sheet(isPresented: $session.needsSignIn) {
            AuthView(model: AuthViewModel(api: environment.api, coordinator: environment.coordinator))
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active, session.isAuthenticated { environment.engine.requestSync() }
        }
        .task(id: scenePhase) {
            guard scenePhase == .active else { return }
            while !Task.isCancelled {
                do {
                    try await Task.sleep(for: Self.periodicSync)
                } catch {
                    return
                }
                if environment.session.isAuthenticated { environment.engine.requestSync() }
            }
        }
    }
}
