import SwiftUI

struct DashboardView: View {
    @State private var model: DashboardViewModel

    init(model: DashboardViewModel) {
        _model = State(initialValue: model)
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

                    BalanceCard(state: model.netWorth, monthNet: model.cashFlow.value?.actual.net,
                                currency: model.baseCurrency) {
                        Task { await model.loadNetWorth() }
                    }

                    MonthSummaryCard(cashFlow: model.cashFlow, budgetLeft: model.budgetLeft,
                                     currency: model.baseCurrency,
                                     retryCashFlow: { Task { await model.loadCashFlow() } },
                                     retryBudget: { Task { await model.loadBudgetLeft() } })

                    QuickActionsCard()

                    RecentTransactionsCard(state: model.recentTransactions) {
                        Task { await model.loadRecentTransactions() }
                    }
                }
                .padding(16)
                .padding(.bottom, 72)
            }
            .background(AppColors.background)
            .refreshable { await model.load() }
            .task { await model.load() }
            .navigationTitle("dashboard.title")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button {} label: { Image(systemName: "bell") }
                        .accessibilityLabel(Text("dashboard.notifications"))
                    Menu {
                        Button("auth.logout", role: .destructive) { model.logout() }
                    } label: {
                        Image(systemName: "person.crop.circle")
                    }
                    .accessibilityLabel(Text("dashboard.account"))
                    .accessibilityIdentifier("dashboard.accountMenu")
                }
            }
            .overlay(alignment: .bottomTrailing) {
                Button {} label: {
                    Image(systemName: "plus")
                        .font(.title2.weight(.semibold))
                        .foregroundStyle(.white)
                        .frame(width: 56, height: 56)
                        .background(AppColors.primary, in: Circle())
                        .shadow(color: .black.opacity(0.2), radius: 4, y: 2)
                }
                .accessibilityLabel(Text("dashboard.add"))
                .padding(24)
            }
        }
    }
}

#Preview {
    DashboardView(model: DashboardViewModel(api: StubAPIClient(), session: SessionStore(tokenStore: InMemoryTokenStore(token: "t"))))
}
