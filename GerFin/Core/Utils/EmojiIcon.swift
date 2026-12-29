import Foundation

enum EmojiIcon {
    static let categoryFallback = "\u{1F3F7}\u{FE0F}"
    static let eventFallback = "\u{1F5D3}\u{FE0F}"

    static func category(_ c: CategoryDTO) -> String {
        icon(c.icon, fallback: categoryFallback)
    }

    static func event(_ e: EventDTO) -> String {
        icon(e.icon, fallback: eventFallback)
    }

    private static func icon(_ value: String?, fallback: String) -> String {
        guard let value, !value.isEmpty else { return fallback }
        return value
    }
}
