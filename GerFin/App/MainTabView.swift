import SwiftUI

struct MainTabView: View {
    let environment: AppEnvironment
    let signIn: () -> Void
    @State private var selection: AppTab = .dashboard

    private var transactionScreens: TransactionScreens {
        TransactionScreens(
            reader: environment.reader, repository: environment.transactions,
            recurring: environment.recurring)
    }

    var body: some View {
        TabView(selection: $selection) {
            Tab("tabs.dashboard", systemImage: "house", value: AppTab.dashboard) {
                NavigationStack { dashboard }
            }
            .accessibilityIdentifier("tab.dashboard")
            Tab("tabs.transactions", systemImage: "list.bullet.rectangle", value: AppTab.transactions) {
                NavigationStack { transactionScreens.list() }
            }
            .accessibilityIdentifier("tab.transactions")
            Tab("tabs.budgets", systemImage: "wallet.bifold", value: AppTab.budgets) {
                NavigationStack {
                    BudgetScreens(reader: environment.reader, budgets: environment.budgets).list()
                }
            }
            .accessibilityIdentifier("tab.budgets")
            Tab("tabs.accounts", systemImage: "creditcard", value: AppTab.accounts) {
                NavigationStack {
                    AccountScreens(reader: environment.reader, repository: environment.accounts).list()
                }
            }
            .accessibilityIdentifier("tab.accounts")
        }
    }

    private var dashboard: DashboardView {
        DashboardView(
            model: DashboardViewModel(
                reader: environment.reader, engine: environment.engine,
                coordinator: environment.coordinator),
            failedChanges: FailedChangesModel(reader: environment.reader, writer: environment.writer),
            screens: transactionScreens,
            categoryScreens: CategoryScreens(
                reader: environment.reader, categories: environment.categories,
                settings: environment.settings),
            recurringScreens: RecurringScreens(reader: environment.reader, recurring: environment.recurring),
            eventScreens: EventScreens(
                reader: environment.reader, events: environment.events,
                transactionScreens: transactionScreens),
            settingsScreens: SettingsScreens(
                reader: environment.reader, settings: environment.settings,
                imports: ImportScreens(environment: environment)),
            signIn: signIn,
            onViewAllTransactions: { selection = .transactions },
            onOpenBudgets: { selection = .budgets },
            onOpenAccounts: { selection = .accounts })
    }
}
