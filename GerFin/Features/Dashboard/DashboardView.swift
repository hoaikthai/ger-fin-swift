import SwiftUI

struct DashboardView: View {
    @State private var model: DashboardViewModel
    @State private var showsFailedChanges = false
    @State private var confirmsLogout = false
    @State private var route: TransactionSheetRoute?
    @State private var showsList = false
    @State private var showsAccounts = false
    @State private var showsCategories = false
    @State private var showsBudgets = false
    @State private var showsRecurring = false
    @State private var showsEvents = false
    @State private var showsSettings = false
    private let failedChanges: FailedChangesModel
    private let screens: TransactionScreens
    private let accountScreens: AccountScreens
    private let categoryScreens: CategoryScreens
    private let budgetScreens: BudgetScreens
    private let recurringScreens: RecurringScreens
    private let eventScreens: EventScreens
    private let settingsScreens: SettingsScreens
    private let signIn: () -> Void

    init(
        model: DashboardViewModel, failedChanges: FailedChangesModel, screens: TransactionScreens,
        accountScreens: AccountScreens, categoryScreens: CategoryScreens,
        budgetScreens: BudgetScreens, recurringScreens: RecurringScreens, eventScreens: EventScreens,
        settingsScreens: SettingsScreens, signIn: @escaping () -> Void
    ) {
        _model = State(initialValue: model)
        self.failedChanges = failedChanges
        self.screens = screens
        self.accountScreens = accountScreens
        self.categoryScreens = categoryScreens
        self.budgetScreens = budgetScreens
        self.recurringScreens = recurringScreens
        self.eventScreens = eventScreens
        self.settingsScreens = settingsScreens
        self.signIn = signIn
    }

    var body: some View {
        NavigationStack {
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
            .task {
                model.reload()
                await model.refresh()
            }
            .onChange(of: model.revision) { model.reload() }
            .onChange(of: model.status.phase) { model.reload() }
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
                        Button("dashboard.budgets") { showsBudgets = true }
                            .accessibilityIdentifier("dashboard.budgets")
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
                Button {
                    route = .new(.expense)
                } label: {
                    Image(systemName: "plus")
                        .font(.title2.weight(.semibold))
                        .foregroundStyle(.white)
                        .frame(width: 56, height: 56)
                        .background(AppColors.primary, in: Circle())
                        .shadow(color: .black.opacity(0.2), radius: 4, y: 2)
                }
                .accessibilityLabel(Text("dashboard.add"))
                .accessibilityIdentifier("dashboard.add")
                .padding(24)
            }
            .sheet(isPresented: $showsFailedChanges) {
                FailedChangesView(model: failedChanges)
            }
            .sheet(item: $route) { screens.sheet($0) }
            .navigationDestination(isPresented: $showsList) { screens.list() }
            .navigationDestination(isPresented: $showsAccounts) { accountScreens.list() }
            .navigationDestination(isPresented: $showsCategories) { categoryScreens.list() }
            .navigationDestination(isPresented: $showsBudgets) { budgetScreens.list() }
            .navigationDestination(isPresented: $showsRecurring) { recurringScreens.list() }
            .navigationDestination(isPresented: $showsEvents) { eventScreens.list() }
            .navigationDestination(isPresented: $showsSettings) { settingsScreens.list() }
            .confirmationDialog("sync.logoutTitle", isPresented: $confirmsLogout, titleVisibility: .visible) {
                Button("sync.logoutConfirm", role: .destructive) { Task { await model.logOut() } }
            } message: {
                Text("sync.logoutMessage")
            }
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
                onBudgetTap: { showsBudgets = true })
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
                onBudgetTap: { showsBudgets = true })
            SpendingCard(insights: content.insights, currency: content.baseCurrency)
            QuickActionsCard { route = .new($0) }
            RecentTransactionsCard(items: content.recent, onSelect: { route = .edit($0) }, onViewAll: { showsList = true })
        }
    }

    private func balanceCard(netWorth: Figure?, monthNet: Decimal?, currency: String, pendingCount: Int) -> some View {
        Button {
            showsAccounts = true
        } label: {
            BalanceCard(netWorth: netWorth, monthNet: monthNet, currency: currency, pendingCount: pendingCount)
        }
        .buttonStyle(.plain)
    }
}

#Preview {
    let environment = AppEnvironment.make(arguments: [AppEnvironment.stubLaunchArgument], info: [:])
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
        signIn: {})
}
