import Foundation

enum EmojiIcon {
    static let categoryFallback = "\u{1F3F7}\u{FE0F}"
    static let eventFallback = "\u{1F5D3}\u{FE0F}"

    static let accountFallback = "\u{1F3E6}"

    static func category(_ c: CategoryDTO) -> String {
        icon(c.icon, fallback: categoryFallback)
    }

    static func event(_ e: EventDTO) -> String {
        icon(e.icon, fallback: eventFallback)
    }

    static func account(_ a: AccountDTO) -> String {
        icon(a.icon, fallback: accountFallback)
    }

    private static func icon(_ value: String?, fallback: String) -> String {
        guard let value, !value.isEmpty else { return fallback }
        return value
    }
}
