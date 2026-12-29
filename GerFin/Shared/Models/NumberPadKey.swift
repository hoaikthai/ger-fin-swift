enum NumberPadKey: Hashable {
    case digit(Int)
    case thousand
    case decimal
    case delete

    static func layout(wholeOnly: Bool) -> [NumberPadKey] {
        (1...9).map { NumberPadKey.digit($0) } + [wholeOnly ? .thousand : .decimal, .digit(0), .delete]
    }
}
