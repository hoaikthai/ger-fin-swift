import SwiftUI

@MainActor
struct SettingsScreens {
    let reader: LocalReader
    let settings: SettingsRepository
    let imports: ImportScreens

    func list() -> SettingsView {
        SettingsView(model: SettingsModel(reader: reader, repository: settings), importFlow: imports.flow)
    }
}
