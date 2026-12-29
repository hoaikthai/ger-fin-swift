import Foundation

enum EmojiRule {
    static let maxBytes = 32

    private static let zeroWidthJoiner: Unicode.Scalar = "\u{200D}"
    private static let variationSelector: Unicode.Scalar = "\u{FE0F}"
    private static let keycap: Unicode.Scalar = "\u{20E3}"
    private static let blackFlag: Unicode.Scalar = "\u{1F3F4}"
    private static let cancelTag: Unicode.Scalar = "\u{E007F}"
    private static let regionalIndicators: ClosedRange<UInt32> = 0x1F1E6...0x1F1FF
    private static let modifiers: ClosedRange<UInt32> = 0x1F3FB...0x1F3FF
    private static let tags: ClosedRange<UInt32> = 0xE0020...0xE007E
    private static let keycapBases: Set<Unicode.Scalar> = Set("0123456789#*".unicodeScalars)

    static func normalized(_ raw: String) -> String? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed.utf8.count <= maxBytes, isSequence(Array(trimmed.unicodeScalars)) else {
            return nil
        }
        return trimmed
    }

    static func lastEmoji(in text: String) -> String? {
        text.reversed().lazy.map(String.init).first { normalized($0) == $0 }
    }

    private static func isSequence(_ scalars: [Unicode.Scalar]) -> Bool {
        var index = 0
        guard element(scalars, at: &index, afterJoiner: false) else { return false }
        while index < scalars.count, scalars[index] == zeroWidthJoiner {
            index += 1
            guard element(scalars, at: &index, afterJoiner: true) else { return false }
        }
        return index == scalars.count
    }

    private static func element(_ scalars: [Unicode.Scalar], at index: inout Int, afterJoiner: Bool) -> Bool {
        guard index < scalars.count else { return false }
        let first = scalars[index]
        let next = index + 1 < scalars.count ? scalars[index + 1] : nil

        if regionalIndicators.contains(first.value) {
            guard let next, regionalIndicators.contains(next.value) else { return false }
            index += 2
            return true
        }
        if keycapBases.contains(first) {
            guard next == variationSelector, index + 2 < scalars.count, scalars[index + 2] == keycap else {
                return false
            }
            index += 3
            return true
        }
        if first == blackFlag, let next, tags.contains(next.value) {
            var cursor = index + 1
            while cursor < scalars.count, tags.contains(scalars[cursor].value) { cursor += 1 }
            guard cursor < scalars.count, scalars[cursor] == cancelTag else { return false }
            index = cursor + 1
            return true
        }

        let properties = first.properties
        let qualified = next == variationSelector || next.map { modifiers.contains($0.value) } == true
        guard properties.isEmojiPresentation || (properties.isEmoji && (qualified || afterJoiner)) else {
            return false
        }
        index += 1
        if index < scalars.count, scalars[index] == variationSelector { index += 1 }
        if index < scalars.count, modifiers.contains(scalars[index].value) { index += 1 }
        return true
    }
}
