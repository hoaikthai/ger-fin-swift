import SwiftUI

@main
struct GerFinApp: App {
    private let environment: AppEnvironment

    init() {
        environment = AppEnvironment.make()
    }

    var body: some Scene {
        WindowGroup {
            RootView(environment: environment)
        }
    }
}
