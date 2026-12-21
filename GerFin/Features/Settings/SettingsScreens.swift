import SwiftUI

@MainActor
struct SettingsScreens {
    let reader: LocalReader
    let settings: SettingsRepository

    func list() -> SettingsView {
        SettingsView(model: SettingsModel(reader: reader, repository: settings))
    }
}
