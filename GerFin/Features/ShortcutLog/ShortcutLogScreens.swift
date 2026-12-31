import SwiftUI

@MainActor
struct ShortcutLogScreens {
    let log: ShortcutRunLog

    func list() -> ShortcutLogListView {
        ShortcutLogListView(model: ShortcutLogListModel(log: log))
    }
}
