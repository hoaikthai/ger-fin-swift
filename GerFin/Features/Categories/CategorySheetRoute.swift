import Foundation

enum CategorySheetRoute: Identifiable, Hashable {
    case new(TransactionType)
    case edit(String)

    var id: String {
        switch self {
        case .new(let type): "new-\(type.rawValue)"
        case .edit(let id): id
        }
    }
}
