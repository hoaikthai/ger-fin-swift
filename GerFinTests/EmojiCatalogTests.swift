import Foundation
import Testing

@testable import GerFin

struct EmojiCatalogTests {
    private var all: [String] { EmojiCatalog.sections.flatMap(\.emoji) }

    @Test func sectionsFollowTheKeyOrder() {
        #expect(
            EmojiCatalog.sections.map(\.id)
                == [
                    "food", "shopping", "home", "transport", "health", "fun", "people", "money",
                    "travel", "other",
                ])
    }

    @Test func totalCountIsAboutOneHundredFifty() {
        #expect((120...160).contains(all.count))
    }

    @Test func hasNoDuplicates() {
        #expect(Set(all).count == all.count)
    }

    @Test func everyEntryIsValidAndUnchanged() {
        for emoji in all {
            #expect(EmojiRule.normalized(emoji) == emoji, "\(emoji)")
        }
    }

    @Test func containsFallbacksAndSeedEmoji() {
        let expected = [
            "\u{1F3F7}\u{FE0F}", "\u{1F5D3}\u{FE0F}", "\u{1F4E6}",
            "\u{1F37D}\u{FE0F}", "\u{2615}", "\u{1F35C}", "\u{1F697}", "\u{26FD}",
            "\u{1F6CD}\u{FE0F}", "\u{1F381}", "\u{2708}\u{FE0F}", "\u{1F4BC}", "\u{1F4B0}",
        ]
        for emoji in expected {
            #expect(all.contains(emoji), "\(emoji)")
        }
    }

    @Test func emptyQueryReturnsEverything() {
        #expect(EmojiCatalog.search("") == EmojiCatalog.sections)
    }

    @Test func searchMatchesScalarNamesCaseInsensitively() {
        #expect(EmojiCatalog.search("pizza").flatMap(\.emoji).contains("\u{1F355}"))
        #expect(EmojiCatalog.search("PIZZA").flatMap(\.emoji).contains("\u{1F355}"))
    }

    @Test func sectionTitleMatchReturnsWholeSection() throws {
        let transport = try #require(EmojiCatalog.sections.first { $0.id == "transport" })
        #expect(EmojiCatalog.search("transport").first(where: { $0.id == "transport" }) == transport)
    }

    @Test func unmatchedQueryIsEmpty() {
        #expect(EmojiCatalog.search("zzzz").isEmpty)
    }

    @Test(arguments: ["variation", "joiner", "selector", "keycap", "zero width"])
    func searchIgnoresHelperScalars(query: String) {
        #expect(EmojiCatalog.search(query).isEmpty)
    }

    @Test func sectionsWithoutMatchesAreLeftOut() {
        let result = EmojiCatalog.search("pizza")
        #expect(!result.isEmpty)
        #expect(result.count < EmojiCatalog.sections.count)
        #expect(result.allSatisfy { !$0.emoji.isEmpty })
    }
}
