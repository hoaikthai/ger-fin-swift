@MainActor
extension CategoryDTO {
    var isTransferCategory: Bool {
        isDefault
            && [
                TransactionRepository.outgoingTransferCategory,
                TransactionRepository.incomingTransferCategory,
            ].contains(name)
    }
}
