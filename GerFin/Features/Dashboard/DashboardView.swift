import SwiftUI

struct DashboardView: View {
    @State private var model: DashboardViewModel
    @State private var showsFailedChanges = false
    @State private var confirmsLogout = false
    @State private var route: TransactionSheetRoute?
    @State private var showsCategories = false
    @State private var showsRecurring = false
    @State private var showsEvents = false
    @State private var showsSettings = false
    @State private var showsReportsSoon = false
    @AppStorage("dashboard.hidesBalance") private var hidesBalance = false
    private let failedChanges: FailedChangesModel
    private let screens: TransactionScreens
    private let categoryScreens: CategoryScreens
    private let recurringScreens: RecurringScreens
    private let eventScreens: EventScreens
    private let settingsScreens: SettingsScreens
    private let signIn: () -> Void
    private let onViewAllTransactions: () -> Void
    private let onOpenBudgets: () -> Void
    private let onOpenAccounts: () -> Void

    init(
        model: DashboardViewModel, failedChanges: FailedChangesModel, screens: TransactionScreens,
        categoryScreens: CategoryScreens, recurringScreens: RecurringScreens, eventScreens: EventScreens,
        settingsScreens: SettingsScreens, signIn: @escaping () -> Void,
        onViewAllTransactions: @escaping () -> Void, onOpenBudgets: @escaping () -> Void,
        onOpenAccounts: @escaping () -> Void
    ) {
        _model = State(initialValue: model)
        self.failedChanges = failedChanges
        self.screens = screens
        self.categoryScreens = categoryScreens
        self.recurringScreens = recurringScreens
        self.eventScreens = eventScreens
        self.settingsScreens = settingsScreens
        self.signIn = signIn
        self.onViewAllTransactions = onViewAllTransactions
        self.onOpenBudgets = onOpenBudgets
        self.onOpenAccounts = onOpenAccounts
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("dashboard.welcome")
                        .font(.title2.bold())
                    Text("dashboard.overview")
                        .foregroundStyle(.secondary)
                }
                .padding(.bottom, 8)

                SyncBanner(status: model.status, signIn: signIn, showFailed: { showsFailedChanges = true })

                if let message = model.errorMessage {
                    ErrorBanner(message: message, onDismiss: { model.dismissError() })
                }

                content
            }
            .padding(16)
            .padding(.bottom, 72)
        }
        .background(AppColors.background)
        .refreshable { await model.refresh() }
        .task { await model.appear() }
        .onDisappear { model.disappear() }
        .onChange(of: model.revision) { model.revisionChanged() }
        .onChange(of: model.status.phase) { model.phaseChanged() }
        .navigationTitle("dashboard.title")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                Button {
                } label: {
                    Image(systemName: "bell")
                }
                .accessibilityLabel(Text("dashboard.notifications"))
                Menu {
                    Button("dashboard.categories") { showsCategories = true }
                        .accessibilityIdentifier("dashboard.categories")
                    Button("dashboard.recurring") { showsRecurring = true }
                        .accessibilityIdentifier("dashboard.recurring")
                    Button("dashboard.events") { showsEvents = true }
                        .accessibilityIdentifier("dashboard.events")
                    Button("dashboard.settings") { showsSettings = true }
                        .accessibilityIdentifier("dashboard.settings")
                    Button("auth.logout", role: .destructive) {
                        if model.hasUnsyncedChanges {
                            confirmsLogout = true
                        } else {
                            Task { await model.logOut() }
                        }
                    }
                } label: {
                    Image(systemName: "person.crop.circle")
                }
                .accessibilityLabel(Text("dashboard.account"))
                .accessibilityIdentifier("dashboard.accountMenu")
            }
        }
        .overlay(alignment: .bottomTrailing) {
            AddTransactionButton(identifier: "dashboard.add") { route = .new(.expense) }
        }
        .sheet(isPresented: $showsFailedChanges) {
            FailedChangesView(model: failedChanges)
        }
        .sheet(item: $route) { screens.sheet($0) }
        .navigationDestination(isPresented: $showsCategories) {
            categoryScreens.list().toolbarVisibility(.hidden, for: .tabBar)
        }
        .navigationDestination(isPresented: $showsRecurring) {
            recurringScreens.list().toolbarVisibility(.hidden, for: .tabBar)
        }
        .navigationDestination(isPresented: $showsEvents) {
            eventScreens.list().toolbarVisibility(.hidden, for: .tabBar)
        }
        .navigationDestination(isPresented: $showsSettings) {
            settingsScreens.list().toolbarVisibility(.hidden, for: .tabBar)
        }
        .alert("dashboard.reportsComingSoon", isPresented: $showsReportsSoon) {
            Button("common.ok") {}
        }
        .confirmationDialog("sync.logoutTitle", isPresented: $confirmsLogout, titleVisibility: .visible) {
            Button("sync.logoutConfirm", role: .destructive) { Task { await model.logOut() } }
        } message: {
            Text("sync.logoutMessage")
        }
    }

    @ViewBuilder
    private var content: some View {
        switch model.state {
        case .settingUp:
            Text("dashboard.settingUp")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            balanceCard(netWorth: nil, monthNet: nil, currency: DashboardViewModel.fallbackCurrency, pendingCount: 0)
            MonthSummaryCard(
                cashFlow: nil, budgetLeft: nil, currency: DashboardViewModel.fallbackCurrency,
                onBudgetTap: onOpenBudgets)
            RecentTransactionsCard(items: nil, onSelect: { _ in }, onViewAll: {})
        case .unavailableOffline:
            Label("dashboard.unavailableOffline", systemImage: "wifi.slash")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .cardStyle()
        case .ready(let content):
            balanceCard(
                netWorth: content.netWorth, monthNet: content.cashFlow.net,
                currency: content.baseCurrency, pendingCount: content.pendingCount)
            MonthSummaryCard(
                cashFlow: content.cashFlow, budgetLeft: content.budgetLeft, currency: content.baseCurrency,
                onBudgetTap: onOpenBudgets)
            SpendingCard(insights: content.insights, currency: content.baseCurrency)
            QuickActionsCard(onSelect: { route = .new($0) }, onReports: { showsReportsSoon = true })
            RecentTransactionsCard(items: content.recent, onSelect: { route = .edit($0) }, onViewAll: onViewAllTransactions)
        }
    }

    private func balanceCard(netWorth: Figure?, monthNet: Decimal?, currency: String, pendingCount: Int) -> some View {
        BalanceCard(
            netWorth: netWorth, monthNet: monthNet, currency: currency, pendingCount: pendingCount,
            isHidden: $hidesBalance, onOpen: onOpenAccounts)
    }
}

#Preview {
    let environment = AppEnvironment.make(arguments: [AppEnvironment.stubLaunchArgument], info: [:])
    NavigationStack {
        DashboardView(
            model: DashboardViewModel(
                reader: environment.reader, engine: environment.engine,
                coordinator: environment.coordinator),
            failedChanges: FailedChangesModel(reader: environment.reader, writer: environment.writer),
            screens: TransactionScreens(
                reader: environment.reader, repository: environment.transactions,
                recurring: environment.recurring),
            categoryScreens: CategoryScreens(
                reader: environment.reader, categories: environment.categories,
                settings: environment.settings),
            recurringScreens: RecurringScreens(reader: environment.reader, recurring: environment.recurring),
            eventScreens: EventScreens(
                reader: environment.reader, events: environment.events,
                transactionScreens: TransactionScreens(
                    reader: environment.reader, repository: environment.transactions,
                    recurring: environment.recurring)),
            settingsScreens: SettingsScreens(
                reader: environment.reader, settings: environment.settings,
                imports: ImportScreens(environment: environment)),
            signIn: {}, onViewAllTransactions: {}, onOpenBudgets: {}, onOpenAccounts: {})
    }
}
