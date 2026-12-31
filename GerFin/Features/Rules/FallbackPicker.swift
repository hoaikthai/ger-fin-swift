struct FallbackPicker: Identifiable {
    let type: TransactionType

    var id: String { type.rawValue }
}
