import Foundation

/// Composition root: decides which token store, API client and database the app runs with.
@MainActor
struct AppEnvironment {
    static let stubLaunchArgument = "-uiTestStubAPI"

    let session: SessionStore
    let api: any APIClient
    let store: LocalStore
    let coordinator: SessionCoordinator

    static func make(
        arguments: [String] = ProcessInfo.processInfo.arguments,
        info: [String: Any] = Bundle.main.infoDictionary ?? [:]
    ) -> AppEnvironment {
        if arguments.contains(stubLaunchArgument) {
            return assemble(session: SessionStore(tokenStore: InMemoryTokenStore()), api: StubAPIClient(),
                            store: openStore(inMemory: true))
        }
        let tokenStore = KeychainTokenStore()
        let session = SessionStore(tokenStore: tokenStore)
        let baseURL = apiBaseURL(from: info)
        let refreshClient = LiveAPIClient(baseURL: baseURL, tokens: NoAccessToken())
        let auth = AuthSession(
            store: tokenStore,
            onNeedsSignIn: { await MainActor.run { session.needsSignIn = true } },
            refresher: { try await refreshClient.send(Endpoints.refresh(token: $0)) }
        )
        return assemble(session: session, api: LiveAPIClient(baseURL: baseURL, tokens: auth),
                        store: openStore(inMemory: false))
    }

    static func apiBaseURL(from info: [String: Any]) -> URL {
        guard let raw = info["APIBaseURL"] as? String, let url = URL(string: raw), url.scheme != nil else {
            fatalError("APIBaseURL missing or invalid in Info.plist — check Config/*.xcconfig")
        }
        return url
    }

    private static func assemble(session: SessionStore, api: any APIClient, store: LocalStore) -> AppEnvironment {
        AppEnvironment(session: session, api: api, store: store,
                       coordinator: SessionCoordinator(api: api, session: session, store: store))
    }

    private static func openStore(inMemory: Bool) -> LocalStore {
        do {
            return try LocalStore(inMemory: inMemory)
        } catch {
            fatalError("Cannot open the local database: \(error)")
        }
    }
}
