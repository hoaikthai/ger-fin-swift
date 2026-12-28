enum ImportDetail: String, Hashable {
    case wallets, categories, events, transfers, duplicates, invalid, warnings

    var identifier: String { "import.section.\(rawValue)" }
}
