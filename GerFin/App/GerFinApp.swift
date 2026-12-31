import AppIntents
import SwiftUI

@main
struct GerFinApp: App {
    private let environment: AppEnvironment

    init() {
        environment = AppEnvironment.make()
        let services = ShortcutServices(environment: environment)
        AppDependencyManager.shared.add(dependency: services)
    }

    var body: some Scene {
        WindowGroup {
            RootView(environment: environment)
        }
    }
}
