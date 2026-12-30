import Foundation

struct AmountEdit: Equatable {
    let raw: String
    let display: String
    let caret: Int

    static func make(display: String, range: Range<Int>, replacement: String, wholeOnly: Bool) -> AmountEdit? {
        let shown = Array(display)
        let lower = min(max(range.lowerBound, 0), shown.count)
        let upper = min(max(range.upperBound, lower), shown.count)
        let raw = shown.filter { $0 != "," }
        var start = rawOffset(of: lower, in: shown)
        let end = rawOffset(of: upper, in: shown)
        let inserted = Array(AmountInput.raw(fromEditing: replacement, wholeOnly: wholeOnly))
        if !replacement.isEmpty, inserted.isEmpty { return nil }
        if replacement.isEmpty, start == end {
            guard start > 0 else { return nil }
            start -= 1
        }
        let candidate = String(raw[..<start] + inserted + raw[end...])
        guard AmountInput.sanitize(candidate, wholeOnly: wholeOnly) == candidate,
            candidate.prefix(while: { $0 != "." }).count <= AmountInput.maxIntegerDigits
        else { return nil }
        let grouped = AmountInput.display(candidate)
        return AmountEdit(
            raw: candidate, display: grouped, caret: displayOffset(of: start + inserted.count, in: grouped))
    }

    private static func rawOffset(of displayOffset: Int, in shown: [Character]) -> Int {
        shown[..<displayOffset].filter { $0 != "," }.count
    }

    private static func displayOffset(of rawOffset: Int, in grouped: String) -> Int {
        var offset = 0
        var counted = 0
        for character in grouped {
            if counted == rawOffset { break }
            if character != "," { counted += 1 }
            offset += 1
        }
        return offset
    }
}
