import Foundation
import Testing

@testable import GerFin

struct EmojiRuleTests {
    static let family = "\u{1F468}\u{200D}\u{1F469}\u{200D}\u{1F467}"

    @Test(arguments: [
        "\u{1F355}",
        "\u{2615}",
        "\u{2764}\u{FE0F}",
        "1\u{FE0F}\u{20E3}",
        "#\u{FE0F}\u{20E3}",
        "\u{1F44D}\u{1F3FD}",
        family,
        "\u{1F1FB}\u{1F1F3}",
        "\u{1F3F3}\u{FE0F}\u{200D}\u{1F308}",
        "\u{1F469}\u{200D}\u{2695}\u{FE0F}",
        "\u{1F3F4}\u{E0067}\u{E0062}\u{E0073}\u{E0063}\u{E0074}\u{E007F}",
        "\u{1F3FD}",
    ])
    func acceptsUnchanged(value: String) {
        #expect(EmojiRule.normalized(value) == value)
    }

    @Test func trimsWhitespace() {
        #expect(EmojiRule.normalized("  \u{1F35C}  ") == "\u{1F35C}")
        #expect(EmojiRule.normalized("\n\u{1F35C}\t") == "\u{1F35C}")
    }

    @Test(arguments: [
        "",
        "   ",
        "a",
        "ab",
        "Food",
        "1",
        "#",
        "\u{2764}",
        "\u{1F355}\u{1F354}",
        "\u{1F355}a",
        "\u{1F1FB}",
        "1\u{FE0F}",
        "\u{1F468}\u{200D}1",
        Array(repeating: family, count: 9).joined(separator: "\u{200D}"),
    ])
    func rejects(value: String) {
        #expect(EmojiRule.normalized(value) == nil)
    }

    @Test func acceptsExactlyThirtyTwoBytes() {
        let value = String(repeating: "\u{1F355}\u{200D}", count: 4) + "\u{1F355}"
        #expect(value.utf8.count == 32)
        #expect(EmojiRule.normalized(value) == value)
    }

    @Test func rejectsThirtyThreeBytes() {
        let value = "\u{1F44D}\u{1F3FD}\u{200D}\u{1F44D}\u{1F3FD}\u{200D}\u{1F355}\u{200D}\u{1F355}"
        #expect(value.utf8.count == 33)
        #expect(EmojiRule.normalized(value) == nil)
    }

    @Test func maxBytesIsThirtyTwo() {
        #expect(EmojiRule.maxBytes == 32)
    }

    @Test func lastEmoji() {
        #expect(EmojiRule.lastEmoji(in: "\u{1F355} pizza") == "\u{1F355}")
        #expect(EmojiRule.lastEmoji(in: "pizza") == nil)
        #expect(EmojiRule.lastEmoji(in: "\u{1F355}\u{1F354}") == "\u{1F354}")
        #expect(EmojiRule.lastEmoji(in: "a1\u{FE0F}\u{20E3}b") == "1\u{FE0F}\u{20E3}")
        #expect(EmojiRule.lastEmoji(in: "") == nil)
    }
}
