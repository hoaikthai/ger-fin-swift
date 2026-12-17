import Foundation

enum TransactionSheetRoute: Identifiable, Hashable {
    case new(TransactionSheetMode)
    case edit(String)

    var id: String {
        switch self {
        case .new(let mode): "new-\(mode.rawValue)"
        case .edit(let id): "edit-\(id)"
        }
    }
}
