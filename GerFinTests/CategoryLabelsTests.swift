import Testing

@testable import GerFin

@MainActor
struct CategoryLabelsTests {
    @Test func namesAndIconsById() {
        let labels = CategoryLabels([
            Fixtures.category("a", name: "Food", icon: "\u{1F355}"),
            Fixtures.category("b", name: "Misc"),
        ])
        #expect(labels.name("a") == "Food")
        #expect(labels.icon("a") == "\u{1F355}")
        #expect(labels.name("b") == "Misc")
        #expect(labels.icon("b") == EmojiIcon.categoryFallback)
        #expect(EmojiIcon.categoryFallback == "\u{1F3F7}\u{FE0F}")
    }

    @Test func unknownIdIsNil() {
        let labels = CategoryLabels([Fixtures.category("a")])
        #expect(labels.name("zzz") == nil)
        #expect(labels.icon("zzz") == nil)
    }

    @Test func emptyIconFallsBack() {
        let labels = CategoryLabels([Fixtures.category("a", icon: "")])
        #expect(labels.icon("a") == EmojiIcon.categoryFallback)
    }

    @Test func eventIconFallsBack() {
        #expect(EmojiIcon.event(Fixtures.event(icon: "\u{1F3D4}\u{FE0F}")) == "\u{1F3D4}\u{FE0F}")
        #expect(EmojiIcon.event(Fixtures.event()) == EmojiIcon.eventFallback)
        #expect(EmojiIcon.eventFallback == "\u{1F5D3}\u{FE0F}")
    }
}
