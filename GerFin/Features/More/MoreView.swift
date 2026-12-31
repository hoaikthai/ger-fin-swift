import SwiftUI

struct MoreView: View {
    @State private var model: MoreViewModel
    @State private var confirmsLogout = false
    @AppStorage("dashboard.hidesBalance") private var hidesBalance = false
    private let accountScreens: AccountScreens
    private let categoryScreens: CategoryScreens
    private let categoryRuleScreens: CategoryRuleScreens
    private let shortcutLogScreens: ShortcutLogScreens
    private let recurringScreens: RecurringScreens
    private let eventScreens: EventScreens
    private let debtScreens: DebtScreens
    private let settingsScreens: SettingsScreens

    init(
        model: MoreViewModel, accountScreens: AccountScreens, categoryScreens: CategoryScreens,
        categoryRuleScreens: CategoryRuleScreens, shortcutLogScreens: ShortcutLogScreens,
        recurringScreens: RecurringScreens, eventScreens: EventScreens, debtScreens: DebtScreens,
        settingsScreens: SettingsScreens
    ) {
        _model = State(initialValue: model)
        self.accountScreens = accountScreens
        self.categoryScreens = categoryScreens
        self.categoryRuleScreens = categoryRuleScreens
        self.shortcutLogScreens = shortcutLogScreens
        self.recurringScreens = recurringScreens
        self.eventScreens = eventScreens
        self.debtScreens = debtScreens
        self.settingsScreens = settingsScreens
    }

    var body: some View {
        List {
            if let message = model.errorMessage {
                ErrorBanner(message: message, onDismiss: { model.dismissError() })
            }
            Section("more.money") {
                NavigationLink(value: MoreRoute.accounts) {
                    MoreRow(
                        title: "more.accounts", subtitle: model.accountsSummary(hidesBalance: hidesBalance), systemName: "creditcard",
                        tint: AppColors.primary)
                }
                .accessibilityIdentifier("more.accounts")
                NavigationLink(value: MoreRoute.categories) {
                    MoreRow(title: "more.categories", systemName: "square.grid.2x2", tint: .purple)
                }
                .accessibilityIdentifier("more.categories")
                NavigationLink(value: MoreRoute.categoryRules) {
                    MoreRow(title: "more.categoryRules", systemName: "text.badge.checkmark", tint: .indigo)
                }
                .accessibilityIdentifier("more.categoryRules")
                NavigationLink(value: MoreRoute.shortcutLog) {
                    MoreRow(
                        title: "more.shortcutLog", subtitle: String(localized: "more.shortcutLog.subtitle"),
                        systemName: "list.bullet.rectangle.portrait", tint: .pink)
                }
                .accessibilityIdentifier("more.shortcutLog")
                NavigationLink(value: MoreRoute.recurring) {
                    MoreRow(title: "more.recurring", systemName: "arrow.triangle.2.circlepath", tint: .blue)
                }
                .accessibilityIdentifier("more.recurring")
                NavigationLink(value: MoreRoute.events) {
                    MoreRow(title: "more.events", systemName: "calendar", tint: .orange)
                }
                .accessibilityIdentifier("more.events")
                NavigationLink(value: MoreRoute.debts) {
                    MoreRow(
                        title: "more.debts", subtitle: model.debtsSummary, systemName: "person.2", tint: .teal)
                }
                .accessibilityIdentifier("more.debts")
            }
            Section("more.app") {
                NavigationLink(value: MoreRoute.settings) {
                    MoreRow(title: "more.settings", systemName: "gearshape", tint: .gray)
                }
                .accessibilityIdentifier("more.settings")
            }
            Section {
                Button("auth.logout", role: .destructive) {
                    if model.hasUnsyncedChanges {
                        confirmsLogout = true
                    } else {
                        Task { await model.logOut() }
                    }
                }
                .accessibilityIdentifier("more.logout")
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle("more.title")
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(for: MoreRoute.self) { route in
            switch route {
            case .accounts: accountScreens.list()
            case .categories: categoryScreens.list()
            case .categoryRules: categoryRuleScreens.list()
            case .shortcutLog: shortcutLogScreens.list()
            case .recurring: recurringScreens.list()
            case .events: eventScreens.list()
            case .debts: debtScreens.list()
            case .settings: settingsScreens.list()
            }
        }
        .onAppear { model.appear() }
        .onDisappear { model.disappear() }
        .onChange(of: model.revision) { model.revisionChanged() }
        .confirmationDialog("sync.logoutTitle", isPresented: $confirmsLogout, titleVisibility: .visible) {
            Button("sync.logoutConfirm", role: .destructive) { Task { await model.logOut() } }
        } message: {
            Text("sync.logoutMessage")
        }
    }
}
