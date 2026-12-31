import Foundation

/// Composition root: decides which token store, API client, database and network monitor the app runs with.
@MainActor
struct AppEnvironment {
    static let stubLaunchArgument = "-uiTestStubAPI"
    static let signedInLaunchArgument = "-uiTestSignedIn"
    static let offlineLaunchArgument = "-uiTestOffline"
    static let largeDataLaunchArgument = "-uiTestLargeData"

    let session: SessionStore
    let api: any APIClient
    let store: LocalStore
    let reader: LocalReader
    let writer: ChangeWriter
    let transactions: TransactionRepository
    let accounts: AccountRepository
    let categories: CategoryRepository
    let budgets: BudgetRepository
    let recurring: RecurringRepository
    let events: EventRepository
    let categoryRules: CategoryRuleRepository
    let debts: DebtRepository
    let settings: SettingsRepository
    let engine: SyncEngine
    let network: any NetworkMonitoring
    let coordinator: SessionCoordinator
    let importFileReader: any ImportFileReading
    let importPicksFile: Bool
    let shortcutLog: ShortcutRunLog

    static func make(
        arguments: [String] = ProcessInfo.processInfo.arguments,
        info: [String: Any] = Bundle.main.infoDictionary ?? [:]
    ) -> AppEnvironment {
        if arguments.contains(stubLaunchArgument) {
            let signedIn = arguments.contains(signedInLaunchArgument)
            let largeData = arguments.contains(largeDataLaunchArgument)
            let tokens = InMemoryTokenStore(tokens: signedIn ? TokenPair(accessToken: "demo-token", refreshToken: "demo-refresh") : nil)
            let store = openStore(inMemory: true)
            if signedIn {
                do {
                    if largeData {
                        try LargeDemoData.seed(store, now: .now)
                    } else {
                        try DemoData.seed(store, now: .now)
                    }
                } catch {
                    fatalError("Cannot seed the demo store: \(error)")
                }
            }
            let network = FixedNetworkMonitor(isOnline: !arguments.contains(offlineLaunchArgument))
            return assemble(
                session: SessionStore(tokenStore: tokens),
                api: largeData ? StubAPIClient(replies: LargeDemoData.stubReplies) : StubAPIClient(), store: store, network: network,
                shortcutLog: ShortcutRunLog(
                    fileURL: URL.temporaryDirectory.appending(path: "shortcut-log-\(UUID().uuidString).json")),
                importFileReader: FixedImportFile(data: Data("PK".utf8)), importPicksFile: false)
        }
        let tokenStore = KeychainTokenStore()
        let session = SessionStore(tokenStore: tokenStore)
        let baseURL = apiBaseURL(from: info)
        let appVersion = AppVersion.current(from: info)
        let refreshClient = LiveAPIClient(baseURL: baseURL, tokens: NoAccessToken(), appVersion: appVersion)
        let auth = AuthSession(
            store: tokenStore,
            onNeedsSignIn: { await MainActor.run { session.needsSignIn = true } },
            refresher: { try await refreshClient.send(Endpoints.refresh(token: $0)) }
        )
        return assemble(
            session: session, api: LiveAPIClient(baseURL: baseURL, tokens: auth, appVersion: appVersion),
            store: openStore(inMemory: false), network: NetworkMonitor(),
            shortcutLog: ShortcutRunLog(fileURL: ShortcutRunLog.defaultURL()))
    }

    static func apiBaseURL(from info: [String: Any]) -> URL {
        guard let raw = info["APIBaseURL"] as? String, let url = URL(string: raw), url.scheme != nil else {
            fatalError("APIBaseURL missing or invalid in Info.plist — check Config/*.xcconfig")
        }
        return url
    }

    static func assemble(
        session: SessionStore, api: any APIClient, store: LocalStore,
        network: any NetworkMonitoring, shortcutLog: ShortcutRunLog, importFileReader: any ImportFileReading = LiveImportFileReader(),
        importPicksFile: Bool = true
    ) -> AppEnvironment {
        let writer = ChangeWriter(store: store)
        let engine = SyncEngine(store: store, api: api, network: network)
        let coordinator = SessionCoordinator(api: api, session: session, store: store)
        let transactions = TransactionRepository(store: store, writer: writer)
        writer.onWrite = {
            engine.refreshCounts()
            engine.requestSync(after: .seconds(1))
        }
        coordinator.onSignedIn = { engine.requestSync() }
        // Stop any in-flight sync before local data is wiped (log out / different user).
        coordinator.beforeWipe = { await engine.stop() }
        coordinator.afterWipe = { shortcutLog.clear() }
        // Signed out there is nothing to sync, and a token-less request would ask for sign-in.
        network.onChange = { online in if online, session.isAuthenticated { engine.requestSync() } }
        return AppEnvironment(
            session: session, api: api, store: store, reader: LocalReader(store: store),
            writer: writer, transactions: transactions,
            accounts: AccountRepository(store: store, writer: writer),
            categories: CategoryRepository(store: store, writer: writer),
            budgets: BudgetRepository(store: store, writer: writer),
            recurring: RecurringRepository(store: store, writer: writer),
            events: EventRepository(store: store, writer: writer, transactions: transactions),
            categoryRules: CategoryRuleRepository(store: store, writer: writer),
            debts: DebtRepository(store: store, writer: writer, transactions: transactions),
            settings: SettingsRepository(store: store, writer: writer),
            engine: engine, network: network, coordinator: coordinator, importFileReader: importFileReader,
            importPicksFile: importPicksFile, shortcutLog: shortcutLog)
    }

    private static func openStore(inMemory: Bool) -> LocalStore {
        do {
            return inMemory ? try LocalStore(inMemory: true) : try LocalStore.openRecovering()
        } catch {
            fatalError("Cannot open the local database: \(error)")
        }
    }
}
