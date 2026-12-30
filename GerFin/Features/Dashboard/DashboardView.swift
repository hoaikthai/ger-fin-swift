import SwiftUI

struct DashboardView: View {
    @State private var model: DashboardViewModel
    @State private var showsFailedChanges = false
    @State private var route: TransactionSheetRoute?
    @State private var showsReportsSoon = false
    @AppStorage("dashboard.hidesBalance") private var hidesBalance = false
    private let failedChanges: FailedChangesModel
    private let screens: TransactionScreens
    private let signIn: () -> Void
    private let onViewAllTransactions: () -> Void
    private let onOpenBudgets: () -> Void
    private let onOpenAccounts: () -> Void

    init(
        model: DashboardViewModel, failedChanges: FailedChangesModel, screens: TransactionScreens,
        signIn: @escaping () -> Void, onViewAllTransactions: @escaping () -> Void, onOpenBudgets: @escaping () -> Void,
        onOpenAccounts: @escaping () -> Void
    ) {
        _model = State(initialValue: model)
        self.failedChanges = failedChanges
        self.screens = screens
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
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                } label: {
                    Image(systemName: "bell")
                }
                .accessibilityLabel(Text("dashboard.notifications"))
            }
        }
        .overlay(alignment: .bottomTrailing) {
            AddTransactionButton(identifier: "dashboard.add") { route = .new(.expense) }
        }
        .sheet(isPresented: $showsFailedChanges) {
            FailedChangesView(model: failedChanges)
        }
        .sheet(item: $route) { screens.sheet($0) }
        .alert("dashboard.reportsComingSoon", isPresented: $showsReportsSoon) {
            Button("common.ok") {}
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
                reader: environment.reader, engine: environment.engine),
            failedChanges: FailedChangesModel(reader: environment.reader, writer: environment.writer),
            screens: TransactionScreens(
                reader: environment.reader, repository: environment.transactions,
                recurring: environment.recurring),
            signIn: {}, onViewAllTransactions: {}, onOpenBudgets: {}, onOpenAccounts: {})
    }
}
