import Foundation

struct ShortcutLogDay: Identifiable, Equatable {
    let id: Date
    let title: String
    let entries: [ShortcutRunEntry]
}
