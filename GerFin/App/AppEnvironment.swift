import Foundation

/// Composition root: decides which token store and API client the app runs with.
@MainActor
struct AppEnvironment {
    static let stubLaunchArgument = "-uiTestStubAPI"

    let session: SessionStore
    let api: any APIClient

    static func make(
        arguments: [String] = ProcessInfo.processInfo.arguments,
        info: [String: Any] = Bundle.main.infoDictionary ?? [:]
    ) -> AppEnvironment {
        if arguments.contains(stubLaunchArgument) {
            return AppEnvironment(session: SessionStore(tokenStore: InMemoryTokenStore()), api: StubAPIClient())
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
        return AppEnvironment(session: session, api: LiveAPIClient(baseURL: baseURL, tokens: auth))
    }

    static func apiBaseURL(from info: [String: Any]) -> URL {
        guard let raw = info["APIBaseURL"] as? String, let url = URL(string: raw), url.scheme != nil else {
            fatalError("APIBaseURL missing or invalid in Info.plist — check Config/*.xcconfig")
        }
        return url
    }
}
