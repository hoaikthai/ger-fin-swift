import Foundation

struct ParsedNotification: Equatable, Sendable {
    let amount: Decimal
    let currency: String
    let type: TransactionType
}

enum NotificationTransactionParser {
    enum Failure: Error, Equatable {
        case noAmount
        case severalAmounts
        case noDirection
        case conflictingDirection
    }

    private struct Candidate {
        let value: Decimal?
        let currency: String
        let sign: TransactionType?
        let start: Int
    }

    private static let symbols: Set<Character> = ["₫", "đ", "Đ", "$", "€"]
    private static let groupSeparators: Set<Character> = [".", ",", "'", "’"]
    private static let minusSigns: Set<Character> = ["-", "\u{2212}"]
    private static let neighbourSeparators: Set<Character> = [":", "/"]
    private static let balanceMarkers: [[String]] = [
        ["so", "du"], ["sd"], ["balance"], ["bal"], ["han", "muc"], ["limit"], ["available"],
    ]
    private static let segmentBreaks: Set<Character> = ["|", ";"]
    private static let incomeWords: [[String]] = [
        ["credit"], ["ghi", "co"], ["nhan", "duoc"], ["nhan", "tien"], ["received"], ["tien", "vao"],
        ["hoan", "tien"], ["refund"],
    ]
    private static let expenseWords: [[String]] = [
        ["debit"], ["ghi", "no"], ["thanh", "toan"], ["chi", "tieu"], ["payment"], ["tien", "ra"], ["purchase"],
    ]

    static func parse(
        _ text: String, defaultCurrency: String, knownCurrencies: Set<String>
    ) -> Result<ParsedNotification, Failure> {
        let chars = Array(text)
        let candidates = candidates(in: chars, defaultCurrency: defaultCurrency.uppercased(), known: knownCurrencies)
            .filter { $0.sign != nil || !isBalance(segment(in: chars, before: $0.start)) }
        guard !candidates.isEmpty, candidates.allSatisfy({ $0.value != nil }) else { return .failure(.noAmount) }
        let first = candidates[0]
        guard candidates.allSatisfy({ $0.value == first.value && $0.currency == first.currency }),
            let amount = first.value
        else { return .failure(.severalAmounts) }
        let signs = Set(candidates.compactMap(\.sign))
        if signs.count > 1 { return .failure(.conflictingDirection) }
        if let sign = signs.first {
            return .success(ParsedNotification(amount: amount, currency: first.currency, type: sign))
        }
        switch direction(in: text) {
        case .success(let type):
            return .success(ParsedNotification(amount: amount, currency: first.currency, type: type))
        case .failure(let failure):
            return .failure(failure)
        }
    }

    private static func candidates(in chars: [Character], defaultCurrency: String, known: Set<String>)
        -> [Candidate]
    {
        var result: [Candidate] = []
        var index = 0
        while index < chars.count {
            guard isDigit(chars[index]), index == 0 || !isAlphanumeric(chars[index - 1]) || isSymbol(chars, at: index - 1)
            else {
                index += 1
                continue
            }
            let end = runEnd(in: chars, from: index)
            defer { index = end }
            let before = markerBefore(in: chars, at: index, known: known, crossingLines: false)
            let after = markerAfter(in: chars, at: end, known: known, crossingLines: false)
            if after == nil, end < chars.count, chars[end].isLetter { continue }
            if before.marker == nil, index > 0, chars[index - 1].isLetter { continue }
            guard before.marker != nil || after != nil || before.sign != nil else { continue }
            let digits = String(chars[index..<end])
            let currency = before.marker ?? after ?? defaultCurrency
            let distantMarkers = [
                markerBefore(in: chars, at: index, known: known, crossingLines: true).marker,
                markerAfter(in: chars, at: end, known: known, crossingLines: true),
            ]
            let attachedBefore = before.marker != nil && !chars[before.start..<index].contains(where: \.isWhitespace)
            let attachedAfter = after != nil && end < chars.count && !chars[end].isWhitespace
            if touchesOtherDigitGroup(
                chars, start: index, end: end, checkBefore: !attachedBefore, checkAfter: !attachedAfter)
                || (before.sign != nil && after == nil && hasUnknownCode(in: chars, at: end, known: known))
                || distantMarkers.contains(where: { $0 != nil && $0 != currency })
            {
                result.append(Candidate(value: nil, currency: defaultCurrency, sign: before.sign, start: before.start))
                continue
            }
            if let first = before.marker, let second = after, first != second {
                result.append(Candidate(value: nil, currency: first, sign: before.sign, start: before.start))
                continue
            }
            let value = ShortcutAmountParser.number(digits, currency: currency)
            result.append(Candidate(value: value, currency: currency, sign: before.sign, start: before.start))
        }
        return result
    }

    private static func runEnd(in chars: [Character], from start: Int) -> Int {
        var end = start
        while end < chars.count, isDigit(chars[end]) { end += 1 }
        while end < chars.count {
            if chars[end] == "." || chars[end] == ",", end + 1 < chars.count, isDigit(chars[end + 1]) {
                end += 1
                while end < chars.count, isDigit(chars[end]) { end += 1 }
            } else {
                break
            }
        }
        return end
    }

    private static func markerBefore(in chars: [Character], at index: Int, known: Set<String>, crossingLines: Bool)
        -> (marker: String?, sign: TransactionType?, start: Int)
    {
        let leadingSign = sign(in: chars, at: index - 1)
        var position = leadingSign == nil ? index : index - 1
        while position > 0, isGap(chars[position - 1], crossingLines: crossingLines) { position -= 1 }
        var marker: String?
        if isSymbol(chars, at: position - 1) {
            marker = CurrencyMarkers.code(for: String(chars[position - 1]), known: known)
            position -= 1
        } else {
            var wordStart = position
            while wordStart > 0, chars[wordStart - 1].isLetter { wordStart -= 1 }
            let word = String(chars[wordStart..<position])
            if !word.isEmpty, wordStart == 0 || !isAlphanumeric(chars[wordStart - 1]),
                let code = CurrencyMarkers.code(for: word, known: known)
            {
                marker = code
                position = wordStart
            }
        }
        guard let marker else { return (nil, leadingSign, leadingSign == nil ? index : index - 1) }
        if let leadingSign { return (marker, leadingSign, position) }
        if let sign = sign(in: chars, at: position - 1) { return (marker, sign, position - 1) }
        return (marker, nil, position)
    }

    private static func markerAfter(in chars: [Character], at end: Int, known: Set<String>, crossingLines: Bool)
        -> String?
    {
        var position = end
        while position < chars.count, isGap(chars[position], crossingLines: crossingLines) { position += 1 }
        guard position < chars.count else { return nil }
        if symbols.contains(chars[position]), position + 1 == chars.count || !isAlphanumeric(chars[position + 1]) {
            return CurrencyMarkers.code(for: String(chars[position]), known: known)
        }
        var wordEnd = position
        while wordEnd < chars.count, chars[wordEnd].isLetter { wordEnd += 1 }
        guard wordEnd > position, wordEnd == chars.count || !isAlphanumeric(chars[wordEnd]) else { return nil }
        return CurrencyMarkers.code(for: String(chars[position..<wordEnd]), known: known)
    }

    private static func touchesOtherDigitGroup(
        _ chars: [Character], start: Int, end: Int, checkBefore: Bool, checkAfter: Bool
    ) -> Bool {
        if start >= 2, chars[start - 1] == "'" || chars[start - 1] == "’", isDigit(chars[start - 2]) { return true }
        if end + 1 < chars.count, chars[end] == "'" || chars[end] == "’", isDigit(chars[end + 1]) { return true }
        var tokenStart = start
        while tokenStart > 0, !chars[tokenStart - 1].isWhitespace { tokenStart -= 1 }
        var tokenEnd = end
        while tokenEnd < chars.count, !chars[tokenEnd].isWhitespace { tokenEnd += 1 }
        if chars[tokenStart..<start].last(where: isAlphanumeric)?.isNumber == true
            || chars[end..<tokenEnd].first(where: isAlphanumeric)?.isNumber == true
        {
            return true
        }
        return (checkBefore && endsWithDigitGroup(neighbour(in: chars, from: tokenStart, forward: false)))
            || (checkAfter && isDigitGroup(neighbour(in: chars, from: tokenEnd, forward: true)))
    }

    private static func neighbour(in chars: [Character], from index: Int, forward: Bool) -> [Character] {
        var position = index
        while forward ? position < chars.count : position > 0 {
            while forward
                ? position < chars.count && chars[position].isWhitespace
                : position > 0 && chars[position - 1].isWhitespace
            {
                position += forward ? 1 : -1
            }
            let start = position
            while forward
                ? position < chars.count && !chars[position].isWhitespace
                : position > 0 && !chars[position - 1].isWhitespace
            {
                position += forward ? 1 : -1
            }
            let token = forward ? chars[start..<position] : chars[position..<start]
            let parts = token.split(whereSeparator: neighbourSeparators.contains).map(stripped).filter { !$0.isEmpty }
            if let part = forward ? parts.first : parts.last { return part }
        }
        return []
    }

    private static func stripped(_ part: ArraySlice<Character>) -> [Character] {
        guard let first = part.firstIndex(where: isAlphanumeric), let last = part.lastIndex(where: isAlphanumeric)
        else { return [] }
        return Array(part[first...last])
    }

    private static func endsWithDigitGroup(_ word: [Character]) -> Bool {
        var start = word.count
        while start > 0, word[start - 1].isNumber || groupSeparators.contains(word[start - 1]) { start -= 1 }
        while start < word.count, !word[start].isNumber { start += 1 }
        guard start < word.count else { return false }
        return start == 0 || !word[start - 1].isLetter
    }

    private static func isDigitGroup(_ word: [Character]) -> Bool {
        word.contains(where: \.isNumber) && word.allSatisfy { $0.isNumber || groupSeparators.contains($0) }
    }

    private static func isGap(_ character: Character, crossingLines: Bool) -> Bool {
        character.isWhitespace && (crossingLines || !character.isNewline)
    }

    private static func hasUnknownCode(in chars: [Character], at end: Int, known: Set<String>) -> Bool {
        var position = end
        while position < chars.count, chars[position].isWhitespace { position += 1 }
        var wordEnd = position
        while wordEnd < chars.count, chars[wordEnd].isASCII, chars[wordEnd].isLetter { wordEnd += 1 }
        guard wordEnd - position == 3, wordEnd == chars.count || !isAlphanumeric(chars[wordEnd]) else { return false }
        return CurrencyMarkers.code(for: String(chars[position..<wordEnd]), known: known) == nil
    }

    private static func sign(in chars: [Character], at index: Int) -> TransactionType? {
        guard index >= 0, chars[index] == "+" || minusSigns.contains(chars[index]),
            index == 0 || !isAlphanumeric(chars[index - 1])
        else { return nil }
        return chars[index] == "+" ? .income : .expense
    }

    private static func isSymbol(_ chars: [Character], at index: Int) -> Bool {
        guard index >= 0, symbols.contains(chars[index]) else { return false }
        return index == 0 || !chars[index - 1].isLetter
    }

    private static func segment(in chars: [Character], before end: Int) -> String {
        var start = end
        while start > 0, !endsSegment(chars, at: start - 1) { start -= 1 }
        return String(chars[start..<end])
    }

    private static func endsSegment(_ chars: [Character], at index: Int) -> Bool {
        let character = chars[index]
        if character.isNewline || segmentBreaks.contains(character) { return true }
        return character == "." && (index + 1 == chars.count || chars[index + 1].isWhitespace)
    }

    private static func isBalance(_ segment: String) -> Bool {
        let words = words(in: TextFolding.fold(segment)).map(\.word)
        return balanceMarkers.contains { marker in
            words.count >= marker.count
                && (0...(words.count - marker.count)).contains { start in
                    Array(words[start..<(start + marker.count)]) == marker
                }
        }
    }

    private static func direction(in text: String) -> Result<TransactionType, Failure> {
        let tokens = beforeMemo(words(in: TextFolding.fold(text)))
        let words = tokens.map(\.word)
        func found(_ phrases: [[String]]) -> Bool {
            phrases.contains { phrase in
                guard words.count >= phrase.count else { return false }
                return (0...(words.count - phrase.count)).contains { start in
                    Array(words[start..<(start + phrase.count)]) == phrase && !isCardName(tokens, at: start)
                }
            }
        }
        switch (found(incomeWords), found(expenseWords)) {
        case (true, true): return .failure(.conflictingDirection)
        case (true, false): return .success(.income)
        case (false, true): return .success(.expense)
        case (false, false): return .failure(.noDirection)
        }
    }

    private static func beforeMemo(_ tokens: [(word: String, raw: String)]) -> [(word: String, raw: String)] {
        let memo = tokens.indices.first { index in
            tokens[index].raw.hasPrefix("nd:") || tokens[index].word == "nd" || tokens[index].word == "ref"
                || (tokens[index].word == "noi" && index + 1 < tokens.count && tokens[index + 1].word == "dung")
        }
        guard let memo else { return tokens }
        return Array(tokens[..<memo])
    }

    private static func isCardName(_ tokens: [(word: String, raw: String)], at index: Int) -> Bool {
        guard tokens[index].word == "credit" || tokens[index].word == "debit", index + 1 < tokens.count else {
            return false
        }
        let next = tokens[index + 1]
        return next.word == "card" || next.raw.hasPrefix("*")
    }

    private static func words(in folded: String) -> [(word: String, raw: String)] {
        folded.split(whereSeparator: \.isWhitespace).compactMap { raw in
            let word = raw.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
            return word.isEmpty ? nil : (word, String(raw))
        }
    }

    private static func isDigit(_ character: Character) -> Bool {
        character.isASCII && character.isNumber
    }

    private static func isAlphanumeric(_ character: Character) -> Bool {
        character.isLetter || character.isNumber
    }
}
