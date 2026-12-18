import Foundation

enum AccountSheetRoute: Identifiable, Hashable {
    case new
    case edit(String)

    var id: String {
        switch self {
        case .new: "new"
        case .edit(let id): id
        }
    }
}
