import Foundation

struct EmojiSection: Identifiable, Equatable {
    let id: String
    let title: String
    let emoji: [String]
}

enum EmojiCatalog {
    static let sections: [EmojiSection] = [
        EmojiSection(
            id: "food",
            title: String(localized: "emoji.section.food"),
            emoji: [
                "🍽️",
                "☕",
                "🍜",
                "🍕",
                "🍔",
                "🍟",
                "🌮",
                "🍣",
                "🍱",
                "🥗",
                "🍎",
                "🥖",
                "🛒",
                "🍺",
                "🍷",
                "🍰",
                "🥩",
                "🍳",
            ]
        ),
        EmojiSection(
            id: "shopping",
            title: String(localized: "emoji.section.shopping"),
            emoji: [
                "🛍️",
                "👕",
                "👗",
                "👟",
                "👜",
                "💄",
                "📱",
                "💻",
                "🎧",
                "⌚",
                "🛋️",
                "👓",
                "🧸",
                "🪑",
            ]
        ),
        EmojiSection(
            id: "home",
            title: String(localized: "emoji.section.home"),
            emoji: [
                "🏠",
                "💡",
                "🔌",
                "💧",
                "🔥",
                "🛠️",
                "🧹",
                "🧺",
                "🛏️",
                "🚿",
                "📞",
                "🌐",
                "📺",
                "🔑",
                "🧾",
                "🏢",
            ]
        ),
        EmojiSection(
            id: "transport",
            title: String(localized: "emoji.section.transport"),
            emoji: [
                "🚗",
                "⛽",
                "🚌",
                "🚆",
                "🚇",
                "🚕",
                "🚲",
                "🛵",
                "🚢",
                "🅿️",
                "🛣️",
                "🚦",
                "🚖",
                "🏍️",
            ]
        ),
        EmojiSection(
            id: "health",
            title: String(localized: "emoji.section.health"),
            emoji: [
                "💊",
                "🏥",
                "🩺",
                "🦷",
                "🧘",
                "🏋️",
                "🏃",
                "🩹",
                "💉",
                "🧴",
                "💇",
                "🧠",
                "🩸",
                "🧬",
            ]
        ),
        EmojiSection(
            id: "fun",
            title: String(localized: "emoji.section.fun"),
            emoji: [
                "🎮",
                "🎬",
                "🎵",
                "🎤",
                "🎨",
                "📚",
                "⚽",
                "🎾",
                "🏀",
                "🎲",
                "🎯",
                "🎭",
                "🎟️",
                "🎳",
                "🏊",
                "🎸",
            ]
        ),
        EmojiSection(
            id: "people",
            title: String(localized: "emoji.section.people"),
            emoji: [
                "🎁",
                "👶",
                "🧒",
                "👪",
                "👨‍👩‍👧",
                "❤️",
                "💐",
                "🐶",
                "🐱",
                "🎂",
                "🎓",
                "💍",
                "🤝",
                "🎉",
            ]
        ),
        EmojiSection(
            id: "money",
            title: String(localized: "emoji.section.money"),
            emoji: [
                "💰",
                "💼",
                "💵",
                "💳",
                "🏦",
                "📈",
                "📉",
                "🪙",
                "💸",
                "💎",
                "🏧",
                "📊",
                "🧮",
                "🖥️",
                "📝",
                "⚖️",
                "🧑‍💻",
                "🏆",
            ]
        ),
        EmojiSection(
            id: "travel",
            title: String(localized: "emoji.section.travel"),
            emoji: [
                "✈️",
                "🧳",
                "🏨",
                "🏖️",
                "🏕️",
                "🗺️",
                "🎫",
                "🌍",
                "🗓️",
                "🎄",
                "🎆",
                "🏔️",
                "🛂",
                "⛱️",
                "🚀",
                "🎡",
            ]
        ),
        EmojiSection(
            id: "other",
            title: String(localized: "emoji.section.other"),
            emoji: [
                "🏷️",
                "📦",
                "⭐",
                "❓",
                "🔖",
                "📌",
                "🔔",
                "🌱",
                "♻️",
                "⚠️",
                "🧩",
                "🔒",
            ]
        ),
    ]

    static func search(_ query: String) -> [EmojiSection] {
        let needle = fold(query.trimmingCharacters(in: .whitespacesAndNewlines))
        guard !needle.isEmpty else { return sections }
        return sections.compactMap { section in
            if fold(section.title).contains(needle) { return section }
            let matches = section.emoji.filter { matches($0, needle) }
            return matches.isEmpty ? nil : EmojiSection(id: section.id, title: section.title, emoji: matches)
        }
    }

    private static func matches(_ emoji: String, _ needle: String) -> Bool {
        emoji.unicodeScalars.contains { scalar in
            !isHelper(scalar) && scalar.properties.name.map { fold($0).contains(needle) } ?? false
        }
    }

    private static func isHelper(_ scalar: Unicode.Scalar) -> Bool {
        switch scalar.value {
        case 0xFE0F, 0x200D, 0x20E3, 0x1F3FB...0x1F3FF, 0xE0020...0xE007F: true
        default: false
        }
    }

    private static func fold(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
    }
}
