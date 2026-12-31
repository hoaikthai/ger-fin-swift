import SwiftUI

struct MainTabView: View {
    let environment: AppEnvironment
    let signIn: () -> Void
    @State private var selection: AppTab = .dashboard
    @State private var morePath = NavigationPath()
    @State private var dashboardPath = NavigationPath()

    private var transactionScreens: TransactionScreens {
        TransactionScreens(
            reader: environment.reader, repository: environment.transactions,
            recurring: environment.recurring,
            rules: CategoryRuleScreens(
                reader: environment.reader, rules: environment.categoryRules, settings: environment.settings))
    }

    private var reportScreens: ReportScreens {
        ReportScreens(reader: environment.reader, transactions: transactionScreens)
    }

    var body: some View {
        TabView(selection: $selection) {
            Tab("tabs.dashboard", systemImage: "house", value: AppTab.dashboard) {
                NavigationStack(path: $dashboardPath) {
                    dashboard
                        .navigationDestination(for: ReportsRoute.self) { reportScreens.destination($0) }
                }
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
            Tab("tabs.more", systemImage: "ellipsis.circle", value: AppTab.more) {
                NavigationStack(path: $morePath) { more }
            }
            .accessibilityIdentifier("tab.more")
        }
    }

    private var dashboard: DashboardView {
        DashboardView(
            model: DashboardViewModel(
                reader: environment.reader, engine: environment.engine),
            failedChanges: FailedChangesModel(reader: environment.reader, writer: environment.writer),
            screens: transactionScreens,
            signIn: signIn,
            onViewAllTransactions: { selection = .transactions },
            onOpenBudgets: { selection = .budgets },
            onOpenAccounts: {
                morePath = NavigationPath([MoreRoute.accounts])
                selection = .more
            },
            onOpenReports: { dashboardPath.append(ReportsRoute.overview) })
    }

    private var more: MoreView {
        MoreView(
            model: MoreViewModel(
                reader: environment.reader, engine: environment.engine,
                coordinator: environment.coordinator),
            accountScreens: AccountScreens(reader: environment.reader, repository: environment.accounts),
            categoryScreens: CategoryScreens(
                reader: environment.reader, categories: environment.categories,
                settings: environment.settings),
            categoryRuleScreens: CategoryRuleScreens(
                reader: environment.reader, rules: environment.categoryRules, settings: environment.settings),
            shortcutLogScreens: ShortcutLogScreens(log: environment.shortcutLog),
            recurringScreens: RecurringScreens(reader: environment.reader, recurring: environment.recurring),
            eventScreens: EventScreens(
                reader: environment.reader, events: environment.events,
                transactionScreens: transactionScreens),
            debtScreens: DebtScreens(reader: environment.reader, debts: environment.debts),
            settingsScreens: SettingsScreens(
                reader: environment.reader, settings: environment.settings,
                imports: ImportScreens(environment: environment)))
    }
}
